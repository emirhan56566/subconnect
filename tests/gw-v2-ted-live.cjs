'use strict';
const fs=require('node:fs'),assert=require('node:assert/strict');
const adapter=fs.readFileSync('supabase/functions/gw-v2/ted-adapter.js','utf8').replace(/\nexport \{normalizeTed,normalizeBatch,sectorFor\};\s*$/,'');
const {normalizeBatch}=new Function(adapter+'\nreturn {normalizeBatch};')();
(async()=>{
 const today=new Date().toISOString().slice(0,10).replaceAll('-','');
 const body={query:'deadline-receipt-tender-date-lot >= '+today,fields:['publication-number','notice-title','buyer-country','classification-cpv','deadline-receipt-tender-date-lot'],scope:'ACTIVE',page:1,limit:10};
 const r=await fetch('https://api.ted.europa.eu/v3/notices/search',{method:'POST',headers:{'Content-Type':'application/json','Accept':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(25000),redirect:'error'});
 if(!r.ok){const msg=(await r.text()).slice(0,600);throw new Error('TED HTTP '+r.status+': '+msg)}
 const data=await r.json();assert.ok(Array.isArray(data.notices),'TED response shape');
 const items=normalizeBatch(data);
 assert.ok(data.notices.length>0&&items.length>0,'Expected at least one normalized active notice');
 console.log('TED HTTP '+r.status+'; received '+data.notices.length+' public notices, normalized '+items.length+'. No notices stored or published.');
})().catch(e=>{console.error(e.message);process.exitCode=1});
