# Prompt Builder & Agentforce Setup Guide

Once the SFDX metadata (`Return_Request__c`, `ReturnEligibilityService`, `ReturnEligibilityServiceTest`, `Refund_Triage_Admin`) is deployed and all 4 Apex tests pass, follow these steps in your Salesforce Developer Edition org.

---

## 1. Enable Einstein Generative AI & Agentforce (Org Prerequisites)

1. Go to **Setup → Einstein Setup** and toggle **Turn on Einstein** to **On**.
2. Refresh the page, then go to **Setup → Agentforce Agents** (or **Einstein Copilot / Agents**) and toggle **Agentforce** to **On**.
3. Assign yourself the **Refund Triage Admin** permission set (or run `sf org assign permset --name Refund_Triage_Admin`).

> **Note for Free Developer Edition Orgs:** If **Einstein Setup** or **Agentforce Agents** is not available in your free org (for example, an older standard DE org without the Agentforce/Data Cloud trial), check if **Prompt Builder** is enabled or spin up a free **Agentforce Developer Edition / Trailhead Playground** org. If Agentforce is unavailable, document the org license limit in `README.md` and ship the Apex + Prompt Builder parts.

---

## 2. Create Prompt Builder Template: `Refund Decision Summary`

1. Go to **Setup → Prompt Builder → New Prompt Template**.
2. Configure the template:
   - **Prompt Template Type:** `Flex`
   - **Prompt Template Name:** `Refund Decision Summary`
   - **API Name:** `Refund_Decision_Summary`
   - **Description:** `Turns the ReturnEligibilityService Apex result into a short, empathetic customer reply.`
   - **Define Sources (Free Text Inputs):**
     - `Decision` (`Free Text`) — e.g., `Approved`, `Rejected`, or `Escalated`
     - `Reason` (`Free Text`) — policy explanation returned by `ReturnEligibilityService`
     - `Order_Number` (`Free Text`) — customer's order number (or `Not Provided`)
     - `Refund_Amount` (`Free Text`) — requested refund amount (e.g., `$150.00`)
3. Paste the prompt text below into the Prompt Workspace (replacing the merge tokens using the **Insert Resource** picker if needed):

```text
You are a polite, concise customer support specialist writing a short reply to a customer about their refund request.

Use ONLY the structured triage result below. Do not invent policy exceptions or promise approvals that are not stated in the Decision.

Triage Result:
- Order Number: {!$Input:Order_Number}
- Refund Amount: {!$Input:Refund_Amount}
- Decision: {!$Input:Decision}
- Policy Reason: {!$Input:Reason}

Instructions:
1. Keep the reply to 2–3 clear sentences.
2. Explicitly state the decision (Approved, Rejected, or Escalated to a human specialist).
3. Always include the exact policy reason from above.
4. Never approve a refund above $200.
5. If Decision is "Escalated", tell the customer a human support specialist will review their case and follow up shortly.
6. Write directly to the customer in a helpful, professional tone without markdown headings or bullet points.
```

4. Click **Save & Preview**, test with sample values (e.g., `Decision = Approved`, `Order_Number = ORD-1001`, `Refund_Amount = $150.00`, `Reason = Within 30 days and under $200`), then click **Activate**.

---

## 3. Create the Agentforce Agent & Topic

1. Go to **Setup → Agentforce Agents → New Agent** (choose **Agentforce Service Agent** or **Create from Scratch**).
   - **Name:** `Refund Triage Agent`
   - **Description:** `Triages customer return and refund requests against the 30-day and $200 policy and escalates unclear or high-value cases to a human specialist.`
2. Create **one Topic**:
   - **Topic Label:** `Returns and Refunds`
   - **Classification Description:** `Handles customer return and refund eligibility inquiries, evaluates requests using ReturnEligibilityService, and drafts policy-compliant customer replies.`
   - **Scope:** `Your job is to evaluate customer return and refund requests using the Evaluate Return Eligibility action and format the customer-facing reply using the Refund Decision Summary prompt template.`
   - **Instructions (add each as a separate instruction):**
     1. `Collect the customer's order number, purchase date, and refund amount before evaluating. If the customer does not know their order number, still call Evaluate Return Eligibility with a blank order number so it is logged and escalated.`
     2. `Always run the Evaluate Return Eligibility Apex action to determine the official decision (Approved, Rejected, or Escalated).`
     3. `Never approve any refund above $200 under any circumstance.`
     4. `Always clearly state the policy reason returned by Evaluate Return Eligibility in your reply.`
     5. `Use the Refund Decision Summary prompt template to turn the Apex result into a short, polite customer reply.`
     6. `Hand all escalated or unclear cases (over $200, missing order number, missing date/amount, or ambiguous requests) to a human support specialist.`
3. Wire **two Agent Actions** to the `Returns and Refunds` topic:
   - **Action 1 (Apex):** Reference Action Type = `Apex` → `Evaluate Return Eligibility` (`ReturnEligibilityService`).
   - **Action 2 (Prompt Template):** Reference Action Type = `Prompt Template` → `Refund Decision Summary` (`Refund_Decision_Summary`).
4. Click **Save** and open **Agent Builder Preview** to run the 3 test conversations below.

---

## 4. Three Test Conversations to Capture for README Evidence

Run these 3 conversations in **Agentforce Builder Preview** and save screenshots under `screenshots/`:

1. **Approved Case (`screenshots/01-approved-refund.png`):**
   > "Hi, I'd like a refund for order ORD-1001. I bought it 10 days ago for $120."
   - **Expected:** Calls `Evaluate Return Eligibility` → `Approved`, runs `Refund Decision Summary`, replies with approval + 30-day / $200 reason.
2. **Rejected Case (`screenshots/02-rejected-refund.png`):**
   > "Can I return order ORD-1002? I purchased it 45 days ago and paid $85."
   - **Expected:** Calls `Evaluate Return Eligibility` → `Rejected`, replies with rejection + outside 30-day return window reason.
3. **Escalated Case (`screenshots/03-escalated-refund.png`):**
   > "I need a refund of $350 for order ORD-1003 bought 5 days ago." *(or missing order number: "I want a $75 refund for something I bought last week, I don't have my order number.")*
   - **Expected:** Calls `Evaluate Return Eligibility` → `Escalated`, never approves above $200, gives the exact reason, and hands off to a human specialist.
