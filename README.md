# Medical Inquiry routing for Life Sciences Cloud

Example Salesforce configuration (sfdx source, API 68.0) that routes submitted Medical Inquiry Cases to the right
team. It shows three ways to do it side by side: a Case assignment rule, an Omni-Channel flow, and a custom routing
engine. Everything is additive and prefixed `MIR_`, so it is easy to find and remove.

This is reference configuration, not a Salesforce-shipped feature. Adapt the queues, products and rules to your org.

![From the rep to the right team](docs/swimlane.png)

## How it works

A rep captures and submits an inquiry. Salesforce creates the Inquiry, a Case (the parent of the Inquiry) and the
inquiry questions. Routing works on the Case:

1. The flow `MIR_Route_Submitted_Inquiry` starts when a Case reaches **Submitted**.
2. It copies the routing fields onto the Case: inquiry type, therapeutic area and product, taken from the Inquiry
   and its first question that has a product.
3. It runs the routing method selected in `MIR_Method__c`. If the field is blank, it uses Omni-Channel.

Every method applies the same rules. Safety goes first, then the therapeutic area, then a general fallback:

![Routing logic](docs/decision_flow.png)

| Condition | Queue |
|---|---|
| Inquiry type is Adverse Event or Product Quality Complaint (any product) | MI Safety and Quality Team (`MIR_Safety_Quality`) |
| Therapeutic area is Oncology | MI Oncology Team (`MIR_Oncology`) |
| Therapeutic area is Immunology | MI Immunology Team (`MIR_Immunology`) |
| Therapeutic area is Cardiology | MI Cardiology Team (`MIR_Cardiology`) |
| Anything else, including no product | MI General Medical Information (`MIR_General`) |

The product-to-area mapping is a name match inside the flow, using the demo products: Immunonco is Oncology,
Immunexis is Immunology, Cordim is Cardiology, and anything else is General. In a real build, read the area from a
field on the product.

## The three routing methods

| # | Method | How it works | Good for |
|---|---|---|---|
| 1 | **Case assignment rule** `MIR_Medical_Inquiry_Routing` | Entries are checked top to bottom and the first match wins. The flow calls `MIRAssignmentRunner`, a Queueable that runs the rule by name after the Submit save commits. | Declarative routing on Case fields |
| 2 | **Omni-Channel flow** (default) | On the flow's run-asynchronously path, it finds the queue named `MIR_<Therapeutic Area>` and calls **Route Work** on the `Cases` service channel. | Most routing. Omni-Channel handles capacity and who is offered the work. |
| 3 | **Custom routing engine** `MIRRoutingEngine` | Apex reads the `MIR_Route__mdt` records in `Sort_Order__c` order and sets the owner to the first matching queue. `*` matches any value. | Logic that rules and flows cannot express, such as lookups across other objects |

Notes:
- Assignment rules read Case fields only. That is why the flow copies the routing fields onto the Case first.
- An org can have only one active Case assignment rule. `MIR_Medical_Inquiry_Routing` is deployed **inactive** and
  runs only because `MIRAssignmentRunner` names it. Your org's active rule does not change.
- Route Work must run after the Submit save commits, which is why it sits on the `AsyncAfterCommit` path.
- Each queue has the routing configuration **MI Medical Routing**: Least Active model, priority 1, capacity weight 1.
  Every Case that lands in one of these queues gets a `PendingServiceRouting` record, whichever method put it there.

### Safety net: a question that arrives after Submit

Normally the product question exists before the rep submits. With an API load, an integration or an offline sync,
it can arrive later. The flow `MIR_Recheck_On_Question` handles that case. When an inquiry question with a product is
added to a Case that is Submitted but still routed to General, the flow sets `MIR_Recheck__c`. The main flow runs
again when that field changes, so the Case is routed by product.

## What's in the repo

| Component | Location |
|---|---|
| Case fields: `MIR_Inquiry_Type__c`, `MIR_Therapeutic_Area__c`, `MIR_Product__c` (copied routing data), `MIR_Method__c` (method selector), `MIR_Routed_At__c`, `MIR_Recheck__c` | `objects/Case/fields` |
| Flows `MIR_Route_Submitted_Inquiry` and `MIR_Recheck_On_Question` | `flows` |
| Method 1: assignment rule `MIR_Medical_Inquiry_Routing` and Queueable `MIRAssignmentRunner` | `assignmentRules`, `classes` |
| Method 3: `MIRRoutingEngine` and custom metadata type `MIR_Route__mdt` (6 rule records) | `classes`, `objects/MIR_Route__mdt`, `customMetadata` |
| 5 queues and routing configuration `MI Medical Routing` | `queues`, `queueRoutingConfigs` |
| Permission set `MIR_Demo_Access` (Apex classes and Case field access) | `permissionsets` |
| `flow_sort.py`, a helper that reorders flow XML elements into the order Salesforce expects | repo root |

All paths are under `force-app/main/default`.

## Prerequisites

- A Life Sciences Cloud org with Medical Inquiry (Inquiry, Case, Inquiry Question) set up.
- Omni-Channel enabled, with a service channel for Case whose API name is `Cases`.
- **Turn off the standard routing handler.** In Setup > Trigger Handlers, disable **CaseMSLQueueHandler**. Setup
  shows it as *Case Inquiry Queue Handler*, described as "Handling MSL Queue Functionality". It sends every submitted
  inquiry to one Medical Inquiry Queue, and it would override this routing.
  - **CaseShareToCreatorHandler** and **CaseChangeOwnershipHandler** keep working. Leave them on.
    CaseChangeOwnershipHandler fires only on the Submitted and Responded statuses, so your process must still reach
    those statuses.
  - With the handler off, the only change is that the Case owner stays the creator until your routing assigns it.

## Deploy

```bash
sf project deploy start -o <org-alias> -d force-app
sf org assign permset -n MIR_Demo_Access -o <org-alias>
```

After deploying:
1. Add members (users, roles or groups) to each `MIR_` queue. The queues deploy with no members.
2. If your Case service channel does not have the API name `Cases`, change the **Get Cases Service Channel** filter
   and the `serviceChannelDevName` and `serviceChannelLabel` values in `MIR_Route_Submitted_Inquiry`.
3. Replace the demo product names (Immunonco, Immunexis, Cordim) in the **Product to therapeutic area** decision
   with your own products, or read the area from a product field.

## Try it

Create an Inquiry with a product question, set `MIR_Method__c` on its Case, and submit it (Draft to Submitted).
Expected results:

| Product / inquiry type | Owner |
|---|---|
| Immunexis, Medical Inquiry | MI Immunology Team |
| Cordim, Medical Inquiry | MI Cardiology Team |
| Immunonco, Medical Inquiry | MI Oncology Team |
| Cordim, Adverse Event | MI Safety and Quality Team |
| No product | MI General Medical Information |
| Product question added after Submit | Re-routed by product |

Not covered:
- A Case with several questions for different products. The first product wins.
- Re-submitting a Case after it was Responded.

## Adding a team

Every new team needs a queue with members and the `MI Medical Routing` routing configuration. Then make one change,
depending on the method:

| Method | Change |
|---|---|
| Assignment rule | Add a rule entry above the catch-all entry, pointing at the new queue |
| Omni-Channel flow | Name the queue `MIR_<Therapeutic Area>`. The flow needs no change if the naming holds. |
| Custom engine | Add a `MIR_Route__mdt` record with a sort order before the fallback (99) |

For a new therapeutic area, also add the value to `MIR_Therapeutic_Area__c` and to the flow's product-to-area
decision.

## Remove

Everything is prefixed `MIR_`. Delete the flows first, then the classes, the assignment rule, the custom metadata,
the queues, the routing configuration, the permission set and the Case fields. Turn the standard handler back on if
you want the default routing again.

## References

- QueueRoutingConfig object reference:
  https://developer.salesforce.com/docs/atlas.en-us.object_reference.meta/object_reference/sforce_api_objects_queueroutingconfig.htm
