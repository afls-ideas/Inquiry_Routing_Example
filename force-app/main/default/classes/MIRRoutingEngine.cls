public with sharing class MIRRoutingEngine {
    @InvocableMethod(label='MIR Custom Routing Engine')
    public static void route(List<Id> caseIds) {
        List<MIR_Route__mdt> rules = [SELECT Inquiry_Type__c, Therapeutic_Area__c, Target_Queue__c FROM MIR_Route__mdt ORDER BY Sort_Order__c];
        Map<String, Id> queues = new Map<String, Id>();
        for (Group g : [SELECT Id, DeveloperName FROM Group WHERE Type = 'Queue' AND DeveloperName LIKE 'MIR_%']) queues.put(g.DeveloperName, g.Id);
        List<Case> cases = [SELECT Id, MIR_Inquiry_Type__c, MIR_Therapeutic_Area__c FROM Case WHERE Id IN :caseIds];
        for (Case c : cases) {
            for (MIR_Route__mdt r : rules) {
                Boolean typeOk = r.Inquiry_Type__c == '*' || r.Inquiry_Type__c == c.MIR_Inquiry_Type__c;
                Boolean areaOk = r.Therapeutic_Area__c == '*' || r.Therapeutic_Area__c == c.MIR_Therapeutic_Area__c;
                if (typeOk && areaOk && queues.containsKey(r.Target_Queue__c)) { c.OwnerId = queues.get(r.Target_Queue__c); break; }
            }
        }
        update cases;
    }
}
