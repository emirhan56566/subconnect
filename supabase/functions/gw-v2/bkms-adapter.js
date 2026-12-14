// BKMS CC0 national E3 pilot; exact notice/version, no personal data.
import { unzipSync } from "npm:fflate@0.8.2";
import { SaxesParser } from "npm:saxes@6.0.0";
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
export function parseNotice(bytes,now=Date.now(),stats=null){
 if(bytes.length>1000000)return null;
 const xml=new TextDecoder("utf-8",{fatal:true}).decode(bytes);
 if(/<!\s*(DOCTYPE|ENTITY)/i.test(xml))return null;
 const stack=[],names=[],dates=[],codes=[],types=[];let id="",version="",root="",changed=false;
 const p=new SaxesParser({xmlns:true});
 p.on("opentag",tag=>{if(stack.length>100)throw Error("XML depth");if(!stack.length)root=tag.local;stack.push({name:tag.local,text:""});if(["Changes","ChangeNotice","NoticeChange"].includes(tag.local))changed=true;});
 p.on("text",v=>{const x=stack.at(-1);if(x)x.text=(x.text+v).slice(0,2000)});
 p.on("closetag",()=>{const x=stack.pop(),path=stack.map(z=>z.name),v=x.text.trim();if(path.length===1&&x.name==="ID")id=v;if(path.length===1&&x.name==="VersionID")version=v;
 if(x.name==="SubTypeCode"&&path.at(-1)==="NoticeSubType")types.push(v);
 if(x.name==="Name"&&path.length===2&&path[1]==="ProcurementProject")names.push(v);
 if(x.name==="EndDate"&&path.some(z=>["TenderSubmissionDeadlinePeriod","ParticipationRequestReceptionPeriod"].includes(z)))dates.push(v);
 if(x.name==="ItemClassificationCode"&&/^\d{8}(?:-\d)?$/.test(v))codes.push(v.slice(0,8));
 });
 p.write(xml).close();
 if(stats){const key=root+":"+types.join(",")+":version="+(/^\d{2}$/.test(version)?"ok":"missing")+":title="+(names[0]?"ok":"missing");stats[key]=(stats[key]||0)+1;}
 if(root!=="ContractNotice"||changed||!types.includes("E3")||!uuid.test(id)||!/^\d{2}$/.test(version)||!names[0])return null;
 const ds=dates.map(v=>{const m=v.match(/^(\d{4}-\d{2}-\d{2})(Z|[+-]\d{2}:\d{2})?$/);return m?Date.parse(m[1]+"T00:00:00"+(m[2]||"+02:00")):NaN}).filter(Number.isFinite);
 if(!ds.length||Math.min(...ds)<=now)return null;
 const cpv_codes=[...new Set(codes)].slice(0,100);
 const sectors=new Set(cpv_codes.map(x=>({"45":"construction","71":"construction","60":"transport","63":"transport","72":"it","48":"it","90":"cleaning","77":"garden","79":"services","50":"industry"})[x.slice(0,2)]||"other"));
 return {notice_id:id,notice_version:version,subtype:"E3",title:names[0].slice(0,120),sector:sectors.size===1?[...sectors][0]:"other",region:"Deutschland",deadline:new Date(Math.min(...ds)).toISOString(),cpv_codes};
}
export async function fetchBkms(day){
 if(!/^\d{4}-\d{2}-\d{2}$/.test(day))throw Error("Invalid day");
 const r=await fetch("https://oeffentlichevergabe.de/api/notice-exports?pubDay="+day+"&format=eforms.zip",{signal:AbortSignal.timeout(20000),redirect:"error"});
 if(!r.ok)throw Error("BKMS HTTP "+r.status);
 const reader=r.body.getReader(),parts=[];let n=0;
 while(true){const {done,value}=await reader.read();if(done)break;n+=value.length;if(n>24*1024*1024){await reader.cancel();throw Error("ZIP size")}parts.push(value)}
 const data=new Uint8Array(n);let i=0;for(const part of parts){data.set(part,i);i+=part.length}
 let expanded=0,files=0;
 const entries=unzipSync(data,{filter:f=>{if(!f.name.toLowerCase().endsWith(".xml")||f.originalSize>1000000)return false;expanded+=f.originalSize;files++;if(expanded>48*1024*1024||files>3000)throw Error("ZIP expanded limit");return true}});
 const items=new Map();let malformed=0;const stats={};
 for(const bytes of Object.values(entries)){try{const x=parseNotice(bytes,Date.now(),stats);if(x)items.set(x.notice_id+":"+x.notice_version,x)}catch{malformed++}}
 return {items:[...items.values()],files,malformed,stats};
}
