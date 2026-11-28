import sys, re
import xml.etree.ElementTree as ET
NS="http://soap.sforce.com/2006/04/metadata"; ET.register_namespace('',NS)
ORDER=['actionCalls','apiVersion','assignments','decisions','description','environments','interviewLabel','label','processType','recordLookups','recordUpdates','recordCreates','start','status','subflows','variables']
for p in sys.argv[1:]:
    t=ET.parse(p); r=t.getroot()
    kids=list(r)
    for k in kids: r.remove(k)
    kids.sort(key=lambda e:ORDER.index(e.tag.split('}')[1]) if e.tag.split('}')[1] in ORDER else 99)
    for k in kids: r.append(k)
    ET.indent(t,space='    ')
    t.write(p,xml_declaration=True,encoding='UTF-8')
