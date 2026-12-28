const assert=require('node:assert/strict'),vm=require('node:vm');
const s=require('node:fs').readFileSync('staging-public/marketplace-staging.js','utf8');
const line=a=>s.split('\n').find(x=>x.startsWith(a));
function section(a,b){const i=s.indexOf(a),j=s.indexOf(b,i);assert(i>=0&&j>i);return s.slice(i,j)}
const events={},nodes={},choices=[{dataset:{gwChoice:'file-0'}},{dataset:{gwChoice:'pdf-0'}}];
choices.forEach(c=>c.scrollIntoView=()=>{});
let opened=[],writes=0,links=[],tab;
const btn=id=>({click:()=>opened.push(id)});
const panel=nodes['gw-proof-direct']={querySelector:()=>null,scrollIntoView(){},focus(){}};
let records=[];const env={run:f=>f(),orderDocFocus:'',busy:false,opsCase:'job',orderDocOpen:null,orderDocExport:null,gwWorkOrigin:null,gwProcessCurrent:{job_id:'job',steps:[{key:'proof'},{key:'order_number',done:true}]},gwFileStates:{stored:'Gespeichert'},erpSwitchCaseTab:t=>tab=t,requestAnimationFrame:f=>f(),esc:x=>String(x).replaceAll('<','&lt;'),card:(t,b)=>t+b,mgHidden:()=>'',erpSection:(k,b)=>b,orderDocPreviewPanel:()=>'',ownerUuid:()=>true,ownerSessionCheck:async()=>{},orderDocClear:()=>{},orderDocLoad:async(j,id,r)=>({job_id:j,document_id:id,revision:r}),
 document:{getElementById:k=>nodes[k],querySelectorAll:q=>q==='[data-gw-choice]'?choices:[],addEventListener:(k,fn)=>events[k]=fn},
 ownerActionRpc:async(name,v)=>{if(name==='gw_erp_order_docs')return {draft_only:true,rows:records};assert.equal(name,'gw_erp_order_doc_batch');assert.equal(v.p_kinds.join(),'service_evidence');assert.equal(v.p_job,'job');writes++;return {recorded:true,draft_only:true,external_action:false,documents:[{document_id:'new',revision:'1'}]}}};
vm.runInNewContext([line('const orderDocKinds='),line('const opButton='),section('async function orderDocWrite','async function orderDocDelete'),section('function gwProofPanel','async function gwPortalSharePanel'),line('function gwStepDestination('),line("document.addEventListener('click',e=>{const el=e.target.closest('[data-gw-step-target]')")].join('\n'),env);
const rows=['offer','service_evidence','mediation_evidence'].map((kind,i)=>({kind,title:'<Test>'+i,revision:'2',document_id:'d'+i,state:'draft'}));
const render=(count,number=true)=>env.erpOrderDocsPanel({id:'job'},null,{draft_only:true,rows:rows.slice(0,count+1)},number?{order_number:'7'}:{},null);
const click=()=>events.click({target:{closest:()=>({dataset:{gwStepTarget:'proof'}})}});
const change=(id,value,children=[])=>events.change({target:{id,value,parentElement:{nextElementSibling:{children}}}});
(async()=>{
 assert.match(render(0),/name="proof_kind" required><option value="service_evidence"/);
 assert.match(render(0,false),/Zur Auftragsnummer/);
 await click();assert.equal(tab,'documents');assert.equal(panel.hidden,false);assert.equal(opened.length,0);
 const d={operation:'generate',proof_kind:'service_evidence'};
 await assert.rejects(env.orderDocWrite('job',d));d.confirm_doc='on';
 await assert.rejects(env.orderDocWrite('job',{...d,proof_kind:'offer'}));assert.equal(writes,1);
 assert.equal(writes,1);assert.equal(env.orderDocOpen.document_id,'new');
 assert.match(render(1),/data-id="d1\|2"/);links=[btn(1)];records=rows.slice(0,2);await click();assert.equal(env.orderDocOpen.document_id,'d1');
 links.push(btn(2));records=[...rows].reverse();await click();assert.equal(env.orderDocOpen.document_id,'d2');assert.equal(env.orderDocFocus,'gw-order-doc-preview');assert.equal(writes,1);assert.match(render(2),/gw-proof-menu/);
 change('gw-proof-menu','1',links);assert.deepEqual(opened,[2]);
 const menu=env.gwDocMenu('job',rows,[{filename:'Bild.png',state:'stored'}],[{title:'PDF',filename:'Anlage.pdf'}]);
 assert.match(menu,/Unterlagen \(5\)/);assert.doesNotMatch(menu,/<Test>/);
 for(const k of ['pdf-0','file-0']){change('gw-doc-menu',k);assert.deepEqual(choices.filter(x=>!x.hidden).map(x=>x.dataset.gwChoice),[k])}
 change('gw-doc-menu','doc-0',[btn(0)]);assert.deepEqual(opened,[2,0]);assert.ok(choices.every(c=>c.hidden));console.log('Proof and menu OK')
})()
