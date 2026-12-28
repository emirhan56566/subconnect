// Pure adapter. No network or secrets. Unit-testable in Node and Deno.
const flatten=v=>typeof v==='string'||typeof v==='number'?[String(v)]:Array.isArray(v)?v.flatMap(flatten):v&&typeof v==='object'?Object.values(v).flatMap(flatten):[];
function sectorFor(v){
 const codes=flatten(v).map(s=>s.match(/^\d{2}/)?.[0]).filter(Boolean);
 const sectors=new Set(codes.map(c=>({45:'construction',71:'construction',60:'transport',63:'transport',72:'it',48:'it',90:'cleaning',77:'garden',79:'services',50:'industry'})[c]||'other'));
 return sectors.size===1?[...sectors][0]:'other';
}
function parseDeadline(value){
 const s=String(value).trim();
 const m=s.match(/^(\d{4})-?(\d{2})-?(\d{2})(Z|[+-]\d{2}:\d{2})?$/);
 if(m){
  const day=m[1]+'-'+m[2]+'-'+m[3];
  const check=new Date(day+'T00:00:00Z');
  if(!Number.isFinite(check.getTime())||check.toISOString().slice(0,10)!==day)return NaN;
  return Date.parse(day+'T00:00:00'+(m[4]||'Z'));
 }
 if(!/^\d{4}-\d{2}-\d{2}T/.test(s)||!/(Z|[+-]\d{2}:\d{2})$/.test(s))return NaN;
 return Date.parse(s);
}
function normalizeTed(raw,now=Date.now()){
 const f=raw?.fields&&typeof raw.fields==='object'?raw.fields:raw;
 if(!f||typeof f!=='object')return null;
 const id=flatten(f['publication-number']??raw?.['publication-number'])[0];
 if(!id||!/^\d{1,9}-\d{4}$/.test(id))return null;
 const titleField=f['notice-title'];const title=(flatten(titleField?.deu??titleField?.eng??titleField?.fra??titleField)[0]||'').trim();
 if(!title)return null;
 // Multi-lot notices: earliest valid deadline, conservative. Date-only expires at start of UTC day.
 const dates=flatten(f['deadline-receipt-tender-date-lot']).map(parseDeadline).filter(Number.isFinite);
 if(!dates.length)return null;
 const deadline=Math.min(...dates);
 if(deadline<=now)return null;
 const cpv_codes=[...new Set(flatten(f['classification-cpv']).map(s=>s.match(/^(\d{8})(?:-\d)?$/)?.[1]).filter(Boolean))].slice(0,100);
 const notice_id=flatten(f['notice-identifier']).find(s=>/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(s))||null;
 const notice_version=flatten(f['notice-version']).find(s=>/^\d{1,3}$/.test(s))||null;
 const cities=[...new Set(flatten(f['place-of-performance-city-lot']).concat(flatten(f['place-of-performance-city-proc'])))].filter(Boolean).slice(0,5);
 const countries=[...new Set(flatten(f['place-of-performance-country-lot']).concat(flatten(f['place-of-performance-country-proc'])))].filter(Boolean).slice(0,5);
 const performance_region=[cities.join(', '),countries.join(', ')].filter(Boolean).join(' · ');
 const actualCountries=countries.filter(s=>/^[A-Z]{3}$/.test(s));
 const buyerCountries=[...new Set(flatten(f['buyer-country']).filter(s=>/^[A-Z]{3}$/.test(s)))].slice(0,5);
 const country_codes=actualCountries.length?actualCountries:buyerCountries;
 const performance_city=cities.length===1&&actualCountries.length===1?cities[0].trim().slice(0,150):null;
 const location_quality=actualCountries.length?'performance_reported':buyerCountries.length?'country_hint':'unknown';
 return {country_codes,performance_city,location_quality,performance_region,notice_id,notice_version,cpv_codes,external_id:id,title:title.slice(0,120),sector:sectorFor(f['classification-cpv']),region:(performance_region||(flatten(f['buyer-country']).join(', ')?'Buyer: '+flatten(f['buyer-country']).join(', '):'EU')).slice(0,150),deadline:new Date(deadline).toISOString()};
}
function normalizeBatch(data,now=Date.now()){
 if(!data||!Array.isArray(data.notices))throw Error('Unexpected TED response');
 const map=new Map();for(const raw of data.notices.slice(0,100)){const item=normalizeTed(raw,now);if(item&&!map.has(item.external_id))map.set(item.external_id,item)}
 return [...map.values()];
}
if(typeof module!=='undefined')module.exports={normalizeTed,normalizeBatch,sectorFor};

export {normalizeTed,normalizeBatch,sectorFor};
