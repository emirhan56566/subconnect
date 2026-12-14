// CanadaBuys open-notice CSV. OGL Canada; no contacts, descriptions or attachments retained.
import { parse } from "npm:csv-parse@5.6.0/sync";
const URL_CSV="https://canadabuys.canada.ca/opendata/pub/openTenderNotice-ouvertAvisAppelOffres.csv";
function date(v){const s=String(v||"").trim();if(/^\d{4}-\d{2}-\d{2}$/.test(s))return Date.parse(s+"T00:00:00Z");if(!/^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:?\d{2})$/i.test(s))return NaN;return Date.parse(s.replace(" ","T"))}
export async function fetchCanada(){
 const res=await fetch(URL_CSV,{signal:AbortSignal.timeout(25000),redirect:"error"});if(!res.ok)throw Error("Canada HTTP "+res.status);
 const reader=res.body.getReader(),parts=[];let n=0;
 while(true){const {done,value}=await reader.read();if(done)break;n+=value.length;if(n>12000000){await reader.cancel();throw Error("Canada CSV limit")}parts.push(value)}
 const buf=new Uint8Array(n);let off=0;for(const p of parts){buf.set(p,off);off+=p.length}
 const rows=parse(new TextDecoder("utf-8",{fatal:true}).decode(buf),{bom:true,columns:true,skip_empty_lines:true,max_record_size:1000000});
 const now=Date.now(),items=new Map(),stats={},diagnostics={};for(const r of rows){
 const status=String(r["tenderStatus-appelOffresStatut-eng"]||"").trim();const type=String(r["noticeType-avisType-eng"]||"").trim();
 const key=status+"|"+type;stats[key]=(stats[key]||0)+1;
 const id=String(r["referenceNumber-numeroReference"]||"").trim();const title=String(r["title-titre-eng"]||r["title-titre-fra"]||"").trim();
 const url=String(r["noticeURL-URLavis-eng"]||"").trim();
 const deadline=date(r["tenderClosingDate-appelOffresDateCloture"]),updated=date(r["amendmentDate-dateModification"]||r["publicationDate-datePublication"]);
 if(/request for proposal/i.test(type)&&!diagnostics.sample){diagnostics.sample={date:String(r["tenderClosingDate-appelOffresDateCloture"]||"").slice(0,40),updated:String(r["amendmentDate-dateModification"]||r["publicationDate-datePublication"]||"").slice(0,40),idValid:/^[A-Za-z0-9._/-]{1,100}$/.test(id),urlPattern:url.replace(/[a-zA-Z0-9_-]+$/,"[id]"),titlePresent:!!title}}
 if(!/^(Open|Amended)$/i.test(status)||!/(notice of proposed procurement|invitation to tender|request for proposal|request for quotation|tender notice|request for tender|notice of intended procurement)/i.test(type)||!/^[A-Za-z0-9._/-]{1,100}$/.test(id)||!title||!/^https:\/\/canadabuys\.canada\.ca\/en\/tender-opportunities\/tender-notice\/[A-Za-z0-9._%-]+\/?$/.test(url)||!Number.isFinite(deadline)||deadline<=now||!Number.isFinite(updated))continue;
 const category=String(r["procurementCategory-categorieApprovisionnement"]||"");
 const region=String(r["regionsOfDelivery-regionsLivraison-eng"]||"Canada").trim();
 const item={id,title:title.slice(0,120),url,deadline:new Date(deadline).toISOString(),updated:new Date(updated).toISOString(),sector:/construction/i.test(category)?"construction":"other",region:region.slice(0,150)};
 if(!items.has(id)||items.get(id).updated<item.updated)items.set(id,item);
 }
 return {items:[...items.values()].sort((a,b)=>b.updated.localeCompare(a.updated)).slice(0,100),rows:rows.length,stats,diagnostics};
}
