public with sharing class MIRAssignmentRunner implements Queueable {
    private List<Id> caseIds;
    public MIRAssignmentRunner(List<Id> caseIds) { this.caseIds = caseIds; }

    // Flow entry point. The rule runs in its own transaction, after the Submit save has
    // committed, so the standard Case handlers cannot overwrite the owner it assigns.
    @InvocableMethod(label='MIR Run Case Assignment Rule')
    public static void run(List<Id> caseIds) {
        System.enqueueJob(new MIRAssignmentRunner(caseIds));
    }

    public void execute(QueueableContext qc) {
        Id ruleId = [SELECT Id FROM AssignmentRule WHERE SobjectType = 'Case' AND Name = 'MIR_Medical_Inquiry_Routing' LIMIT 1].Id;
        Database.DMLOptions dmo = new Database.DMLOptions();
        dmo.assignmentRuleHeader.assignmentRuleId = ruleId;
        List<Case> cases = new List<Case>();
        for (Id i : caseIds) cases.add(new Case(Id = i, MIR_Routed_At__c = System.now()));
        Database.update(cases, dmo);
    }
}
