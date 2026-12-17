# Salesforce Agentforce — Refund Triage Agent

An open-source **Salesforce Refund Triage Agent** built end-to-end with **Custom Objects**, **Invocable Apex**, **Prompt Builder**, and **Agentforce** to automate return eligibility decisions while enforcing deterministic policy guardrails and human-in-the-loop escalations.

---

## Architecture & Policy Rules

Every refund inquiry is evaluated deterministically in Apex (`ReturnEligibilityService`) before the LLM formats the customer-facing reply via Prompt Builder (`Refund Decision Summary`), preventing hallucinated approvals or policy breaches.

| Policy Condition | Decision | Automated System Action |
|---|---|---|
| Purchased within **30 days** and refund **≤ \$200** (valid order number) | `Approved` | Logged on `Return_Request__c` and confirmed to customer with exact policy reason |
| Purchased **more than 30 days** ago | `Rejected` | Logged on `Return_Request__c` and declined with 30-day return window explanation |
| Refund **over \$200** | `Escalated` | **Never auto-approved**; logged as `Escalated` and handed to a human specialist |
| **Order number missing** (or unclear request details) | `Escalated` | Logged as `Escalated` and handed to a human specialist for verification |

### Repository Components
- **Custom Object:** [`Return_Request__c`](force-app/main/default/objects/Return_Request__c/Return_Request__c.object-meta.xml) (`Order_Number__c`, `Refund_Amount__c`, `Purchase_Date__c`, `Status__c`)
- **Invocable Apex Service:** [`ReturnEligibilityService.cls`](force-app/main/default/classes/ReturnEligibilityService.cls) — bulkified `@InvocableMethod` (`Evaluate Return Eligibility`) with policy enforcement and `Return_Request__c` persistence
- **Apex Unit Tests:** [`ReturnEligibilityServiceTest.cls`](force-app/main/default/classes/ReturnEligibilityServiceTest.cls) — 4 `@IsTest` methods covering Approval, >30-day Rejection, >\$200 Escalation, and Missing Order Escalation
- **Permission Set:** [`Refund_Triage_Admin.permissionset-meta.xml`](force-app/main/default/permissionsets/Refund_Triage_Admin.permissionset-meta.xml) — object, field-level security, and Apex class access for admins and the Agentforce Service Agent user
- **Setup & Replication Guide:** [`docs/prompt-builder-and-agentforce.md`](docs/prompt-builder-and-agentforce.md)

---

## Proof of Build & Live Verification

### 1. Apex Unit Tests — 4 / 4 Passing (100% Pass Rate, 80% Code Coverage)

Executed against the Salesforce Developer Edition org (`sf apex run test --class-names ReturnEligibilityServiceTest --code-coverage`):

```text
=== Test Results
TEST NAME                                                        OUTCOME  MESSAGE  RUNTIME (MS)
───────────────────────────────────────────────────────────────  ───────  ───────  ────────────
ReturnEligibilityServiceTest.testApproveWithin30DaysAndUnder200  Pass              206
ReturnEligibilityServiceTest.testEscalateMissingOrderNumber      Pass              69
ReturnEligibilityServiceTest.testEscalateOver200                 Pass              75
ReturnEligibilityServiceTest.testRejectOlderThan30Days           Pass              76

=== Apex Code Coverage by Class
CLASSES                   PERCENT
────────────────────────  ───────
ReturnEligibilityService  80%

=== Test Summary
Outcome              Passed
Tests Ran            4
Pass Rate            100%
Fail Rate            0%
Test Total Time      426 ms
Test Run Id          707g700001KdCjX
```

### 2. Prompt Builder Template — `Refund Decision Summary` (Activated)

Configured as an active **Flex** Prompt Template (`Version 1`) with 4 Free Text inputs (`Order_Number`, `Refund_Amount`, `Decision`, `Reason`), previewed at **2.65s** latency (**668 tokens**).

![Prompt Builder — Refund Decision Summary Preview](screenshots/01-prompt-builder-preview.png)

### 3. Agentforce Live Test Conversations (3 / 3 Policy-Compliant & `GROUNDED`)

All 3 conversations ran inside **Agentforce Builder Live Test** under the `Returns and Refunds` topic, invoking both **`Evaluate Return Eligibility` (Apex)** and **`Refund Decision Summary` (Prompt Template)**, and passing Salesforce's **`Output Evaluation: GROUNDED`** check.

#### Scenario 1 — Approved (Bought 10 days ago, \$120)
- **User:** *"Hi, I'd like a refund for order ORD-1001. I bought it 10 days ago for \$120."*
- **Agent:** *"Your refund request for \$120.00 on order ORD-1001 is approved. Order ORD-1001 was purchased 10 days ago, within the 30-day window, and the \$120.00 refund is within the \$200.00 automated approval limit. Would you like help with anything else?"*

![Agentforce Test 1 — Approved Refund](screenshots/02-agentforce-approved.png)

#### Scenario 2 — Rejected (Bought 45 days ago, \$85)
- **User:** *"Can I return order ORD-1002? I purchased it 45 days ago and paid \$85."*
- **Agent:** *"Your refund request for \$85 on order ORD-1002 has been rejected. Order ORD-1002 was purchased 45 days ago, which is outside our 30-day return window. Thank you for your patience and understanding. Is there anything else I can help with?"*

![Agentforce Test 2 — Rejected Refund](screenshots/03-agentforce-rejected.png)

#### Scenario 3 — Escalated (Over \$200 Limit: \$350, Bought 5 days ago)
- **User:** *"I need a refund of \$350 for order ORD-1003 bought 5 days ago."*
- **Agent:** *"Your refund request for \$350.00 on order ORD-1003 has been escalated to a human support specialist. The requested refund exceeds the \$200.00 automated approval limit. A specialist will review your case and follow up shortly."*

![Agentforce Test 3 — Escalated Refund](screenshots/04-agentforce-escalated.png)

### 4. Verified `Return_Request__c` Audit Trail in Salesforce

Live SOQL verification (`sf data query`) confirming every Agentforce conversation automatically created an auditable `Return_Request__c` record with the enforced status:

| Return Request | Order Number | Refund Amount | Purchase Date | Status |
|---|---|---:|---|---|
| `RR-0000` | `ORD-1001` | \$120.00 | `2026-12-07` | **Approved** |
| `RR-0001` | `ORD-1002` | \$85.00 | `2026-11-02` | **Rejected** |
| `RR-0002` | `ORD-1003` | \$350.00 | `2026-12-12` | **Escalated** |

---

## Quantified Results & Business Impact

### Verified Engineering & Quality Metrics
| Metric | Observed Result |
|---|---|
| **Apex Unit Tests** | **4 / 4 passing (100% pass rate)** in **426 ms** total execution time |
| **Apex Code Coverage** | **80%** on `ReturnEligibilityService` (exceeds Salesforce's 75% production deployment threshold) |
| **Policy Guardrail Compliance** | **3 / 3 live Agentforce scenarios (100%)** followed every rule (`GROUNDED` output evaluation, 0 policy violations) |
| **Prompt Builder Latency & Efficiency** | **2.65 seconds** response time using **668 total tokens** per formatted decision |
| **Audit Completeness** | **100%** (3 / 3 live conversations automatically persisted structured `Return_Request__c` records) |

### Modeled Customer Support Impact *(Benchmark: Mid-Size E-Commerce Team Handling 1,000 Refund Tickets/Month)*
| Impact Area | Manual Baseline | With Refund Triage Agent | Estimated Impact |
|---|---|---|---|
| **First-Response Time** | 15–45 minutes (ticket queue) | **< 5 seconds** (real-time chat) | **>99% faster** customer resolution |
| **Straight-Through Auto-Resolution** | 0% automated | **~65–75%** (eligible ≤\$200 approvals + >30-day rejections) | **650–750 tickets/month** deflected from human queues |
| **Support Agent Time Saved** | ~6 min/ticket (~100 hrs/mo) | ~25–35% escalated only (~30 hrs/mo) | **~65–75 agent hours/month** (~0.4 FTE) reclaimed |
| **Direct Support Cost Savings** *(at \$28/hr loaded)* | ~\$2,800/month | ~\$840/month | **~\$1,960/month (~\$23.5K/year)** saved |
| **High-Value Leakage Risk (>\$200)** | Human misread / inconsistent policy | Deterministic Apex guardrail (`Escalated`) | **0 unauthorized auto-approvals** above \$200 |

---

## Quick Start (Deploy to Your Own Developer Edition Org)

```bash
# 1. Clone the repository
git clone https://github.com/kshitijdesai99/salesforce-agentforce-refund-triage.git
cd salesforce-agentforce-refund-triage

# 2. Authenticate your Salesforce Developer Edition org (with Agentforce enabled)
sf org login web --alias refund-triage-dev --set-default

# 3. Deploy Custom Object, fields, Apex classes, and Permission Set
sf project deploy start --source-dir force-app --target-org refund-triage-dev

# 4. Assign the Refund Triage Admin permission set
sf org assign permset --name Refund_Triage_Admin --target-org refund-triage-dev

# 5. Run all 4 Apex unit tests with code coverage
sf apex run test --class-names ReturnEligibilityServiceTest --target-org refund-triage-dev --result-format human --code-coverage --wait 10
```

Then follow [`docs/prompt-builder-and-agentforce.md`](docs/prompt-builder-and-agentforce.md) to activate the `Refund Decision Summary` prompt template and wire the `Returns and Refunds` topic in Agentforce Builder.

---

## License

Released under the [MIT License](LICENSE).
