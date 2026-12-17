public with sharing class ReturnEligibilityService {
    public static final Integer MAX_RETURN_WINDOW_DAYS = 30;
    public static final Decimal MAX_AUTO_APPROVE_AMOUNT = 200.00;

    public static final String STATUS_APPROVED = 'Approved';
    public static final String STATUS_REJECTED = 'Rejected';
    public static final String STATUS_ESCALATED = 'Escalated';

    public class Request {
        @InvocableVariable(
            label='Order Number'
            description='The customer order number (e.g., ORD-1001). Leave blank if missing or unknown.'
            required=false
        )
        public String orderNumber;

        @InvocableVariable(
            label='Refund Amount'
            description='The requested refund amount in USD.'
            required=false
        )
        public Decimal refundAmount;

        @InvocableVariable(
            label='Purchase Date'
            description='The original purchase date of the order (YYYY-MM-DD).'
            required=false
        )
        public Date purchaseDate;
    }

    public class Response {
        @InvocableVariable(
            label='Decision'
            description='The return triage decision: Approved, Rejected, or Escalated.'
        )
        public String decision;

        @InvocableVariable(
            label='Reason'
            description='Human-readable policy reason explaining why the request was approved, rejected, or escalated.'
        )
        public String reason;

        @InvocableVariable(
            label='Requires Human Review'
            description='True when the request must be handed off to a human support specialist.'
        )
        public Boolean requiresHumanReview;

        @InvocableVariable(
            label='Return Request ID'
            description='The Salesforce record ID of the logged or updated Return_Request__c record.'
        )
        public Id returnRequestId;

        @InvocableVariable(
            label='Order Number'
            description='The evaluated order number, if provided.'
        )
        public String orderNumber;

        @InvocableVariable(
            label='Refund Amount'
            description='The evaluated refund amount.'
        )
        public Decimal refundAmount;

        @InvocableVariable(
            label='Days Since Purchase'
            description='Number of days between the purchase date and today.'
        )
        public Integer daysSincePurchase;
    }

    @InvocableMethod(
        label='Evaluate Return Eligibility'
        description='Evaluates a return request: approves if bought within 30 days and $200 or less; rejects if older than 30 days; escalates if over $200 or order number is missing. Logs the outcome on Return_Request__c.'
        category='Returns and Refunds'
    )
    public static List<Response> evaluateReturnEligibility(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        Set<String> orderNumbers = new Set<String>();
        for (Request req : requests) {
            if (req != null && !String.isBlank(req.orderNumber)) {
                orderNumbers.add(req.orderNumber.trim());
            }
        }

        Map<String, Return_Request__c> existingByOrder = new Map<String, Return_Request__c>();
        if (!orderNumbers.isEmpty()) {
            for (Return_Request__c existing : [
                SELECT Id, Order_Number__c, Refund_Amount__c, Purchase_Date__c, Status__c
                FROM Return_Request__c
                WHERE Order_Number__c IN :orderNumbers
                ORDER BY CreatedDate DESC
            ]) {
                if (!existingByOrder.containsKey(existing.Order_Number__c)) {
                    existingByOrder.put(existing.Order_Number__c, existing);
                }
            }
        }

        List<Return_Request__c> recordsToInsert = new List<Return_Request__c>();
        List<Return_Request__c> recordsToUpdate = new List<Return_Request__c>();
        List<Return_Request__c> orderedRecords = new List<Return_Request__c>();

        Date today = Date.today();

        for (Request req : requests) {
            Response res = new Response();
            String trimmedOrder = (req != null && !String.isBlank(req.orderNumber))
                ? req.orderNumber.trim()
                : null;
            Decimal amount = (req != null) ? req.refundAmount : null;
            Date purchaseDate = (req != null) ? req.purchaseDate : null;

            res.orderNumber = trimmedOrder;
            res.refundAmount = amount;
            res.daysSincePurchase = (purchaseDate != null)
                ? purchaseDate.daysBetween(today)
                : null;

            if (String.isBlank(trimmedOrder)) {
                res.decision = STATUS_ESCALATED;
                res.requiresHumanReview = true;
                res.reason = 'Order number is missing. Escalated to a human support specialist to locate and verify the order.';
            } else if (purchaseDate == null || amount == null) {
                res.decision = STATUS_ESCALATED;
                res.requiresHumanReview = true;
                res.reason = 'Purchase date or refund amount is missing for order ' + trimmedOrder + '. Escalated to a human support specialist for verification.';
            } else if (amount <= 0 || res.daysSincePurchase < 0) {
                res.decision = STATUS_ESCALATED;
                res.requiresHumanReview = true;
                res.reason = 'Order details for ' + trimmedOrder + ' are unclear (invalid amount or future purchase date). Escalated to a human support specialist.';
            } else if (res.daysSincePurchase > MAX_RETURN_WINDOW_DAYS) {
                res.decision = STATUS_REJECTED;
                res.requiresHumanReview = false;
                res.reason = 'Order ' + trimmedOrder + ' was purchased ' + res.daysSincePurchase +
                    ' days ago, which is outside our ' + MAX_RETURN_WINDOW_DAYS + '-day return window.';
            } else if (amount > MAX_AUTO_APPROVE_AMOUNT) {
                res.decision = STATUS_ESCALATED;
                res.requiresHumanReview = true;
                res.reason = 'Requested refund of $' + amount.setScale(2) + ' for order ' + trimmedOrder +
                    ' exceeds the $' + MAX_AUTO_APPROVE_AMOUNT.setScale(2) +
                    ' automated approval limit. Escalated to a human support specialist.';
            } else {
                res.decision = STATUS_APPROVED;
                res.requiresHumanReview = false;
                res.reason = 'Order ' + trimmedOrder + ' was purchased ' + res.daysSincePurchase +
                    ' days ago (within the ' + MAX_RETURN_WINDOW_DAYS + '-day window) and the $' +
                    amount.setScale(2) + ' refund is within the $' + MAX_AUTO_APPROVE_AMOUNT.setScale(2) +
                    ' automated approval limit.';
            }

            Return_Request__c record;
            if (trimmedOrder != null && existingByOrder.containsKey(trimmedOrder)) {
                record = existingByOrder.get(trimmedOrder);
                record.Refund_Amount__c = amount;
                record.Purchase_Date__c = purchaseDate;
                record.Status__c = res.decision;
                recordsToUpdate.add(record);
            } else {
                record = new Return_Request__c(
                    Order_Number__c = trimmedOrder,
                    Refund_Amount__c = amount,
                    Purchase_Date__c = purchaseDate,
                    Status__c = res.decision
                );
                recordsToInsert.add(record);
                if (trimmedOrder != null) {
                    existingByOrder.put(trimmedOrder, record);
                }
            }

            orderedRecords.add(record);
            responses.add(res);
        }

        if (!recordsToInsert.isEmpty()) {
            insert recordsToInsert;
        }
        if (!recordsToUpdate.isEmpty()) {
            update recordsToUpdate;
        }

        for (Integer i = 0; i < responses.size(); i++) {
            responses[i].returnRequestId = orderedRecords[i].Id;
        }

        return responses;
    }
}
