@IsTest
private class ReturnEligibilityServiceTest {

    @IsTest
    static void testApproveWithin30DaysAndUnder200() {
        ReturnEligibilityService.Request req = new ReturnEligibilityService.Request();
        req.orderNumber = 'ORD-1001';
        req.refundAmount = 150.00;
        req.purchaseDate = Date.today().addDays(-10);

        Test.startTest();
        List<ReturnEligibilityService.Response> results =
            ReturnEligibilityService.evaluateReturnEligibility(
                new List<ReturnEligibilityService.Request>{ req }
            );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should return one response.');
        ReturnEligibilityService.Response res = results[0];
        System.assertEquals(ReturnEligibilityService.STATUS_APPROVED, res.decision, 'Eligible request should be approved.');
        System.assertEquals(false, res.requiresHumanReview, 'Approved request should not require human review.');
        System.assertEquals(10, res.daysSincePurchase, 'Days since purchase should be 10.');
        System.assertNotEquals(null, res.returnRequestId, 'Return_Request__c record should be persisted.');
        System.assert(res.reason.contains('30-day'), 'Reason should mention the 30-day window.');

        Return_Request__c saved = [
            SELECT Order_Number__c, Refund_Amount__c, Purchase_Date__c, Status__c
            FROM Return_Request__c
            WHERE Id = :res.returnRequestId
        ];
        System.assertEquals('ORD-1001', saved.Order_Number__c);
        System.assertEquals(150.00, saved.Refund_Amount__c);
        System.assertEquals(ReturnEligibilityService.STATUS_APPROVED, saved.Status__c);
    }

    @IsTest
    static void testRejectOlderThan30Days() {
        ReturnEligibilityService.Request req = new ReturnEligibilityService.Request();
        req.orderNumber = 'ORD-1002';
        req.refundAmount = 85.00;
        req.purchaseDate = Date.today().addDays(-45);

        Test.startTest();
        List<ReturnEligibilityService.Response> results =
            ReturnEligibilityService.evaluateReturnEligibility(
                new List<ReturnEligibilityService.Request>{ req }
            );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should return one response.');
        ReturnEligibilityService.Response res = results[0];
        System.assertEquals(ReturnEligibilityService.STATUS_REJECTED, res.decision, 'Request older than 30 days should be rejected.');
        System.assertEquals(false, res.requiresHumanReview, 'Rejected request should not require human review.');
        System.assertEquals(45, res.daysSincePurchase, 'Days since purchase should be 45.');
        System.assert(res.reason.contains('outside our 30-day return window'), 'Reason should explain the 30-day policy.');

        Return_Request__c saved = [
            SELECT Status__c
            FROM Return_Request__c
            WHERE Id = :res.returnRequestId
        ];
        System.assertEquals(ReturnEligibilityService.STATUS_REJECTED, saved.Status__c);
    }

    @IsTest
    static void testEscalateOver200() {
        ReturnEligibilityService.Request req = new ReturnEligibilityService.Request();
        req.orderNumber = 'ORD-1003';
        req.refundAmount = 250.00;
        req.purchaseDate = Date.today().addDays(-5);

        Test.startTest();
        List<ReturnEligibilityService.Response> results =
            ReturnEligibilityService.evaluateReturnEligibility(
                new List<ReturnEligibilityService.Request>{ req }
            );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should return one response.');
        ReturnEligibilityService.Response res = results[0];
        System.assertEquals(ReturnEligibilityService.STATUS_ESCALATED, res.decision, 'Refund over $200 should be escalated.');
        System.assertEquals(true, res.requiresHumanReview, 'Escalated request must require human review.');
        System.assert(res.reason.contains('200.00'), 'Reason should cite the $200.00 threshold.');

        Return_Request__c saved = [
            SELECT Status__c
            FROM Return_Request__c
            WHERE Id = :res.returnRequestId
        ];
        System.assertEquals(ReturnEligibilityService.STATUS_ESCALATED, saved.Status__c);
    }

    @IsTest
    static void testEscalateMissingOrderNumber() {
        ReturnEligibilityService.Request req = new ReturnEligibilityService.Request();
        req.orderNumber = '';
        req.refundAmount = 75.00;
        req.purchaseDate = Date.today().addDays(-7);

        Test.startTest();
        List<ReturnEligibilityService.Response> results =
            ReturnEligibilityService.evaluateReturnEligibility(
                new List<ReturnEligibilityService.Request>{ req }
            );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should return one response.');
        ReturnEligibilityService.Response res = results[0];
        System.assertEquals(ReturnEligibilityService.STATUS_ESCALATED, res.decision, 'Missing order number should be escalated.');
        System.assertEquals(true, res.requiresHumanReview, 'Missing order must require human review.');
        System.assert(res.reason.contains('Order number is missing'), 'Reason should note the missing order number.');

        Return_Request__c saved = [
            SELECT Order_Number__c, Status__c
            FROM Return_Request__c
            WHERE Id = :res.returnRequestId
        ];
        System.assertEquals(null, saved.Order_Number__c);
        System.assertEquals(ReturnEligibilityService.STATUS_ESCALATED, saved.Status__c);
    }
}
