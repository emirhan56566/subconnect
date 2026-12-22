export function documentsQA(source, revision){
 const line=a=>source.split('\n').find(x=>x.startsWith(a))
 const section=(a,b)=>{const i=source.indexOf(a),j=source.indexOf(b,i);if(i<0||j<=i)throw Error(a);return source.slice(i,j)}
 const setup=`
 let busy=false,opsCase='job',erpCaseTab='process',orderDocOpen=null,orderDocExport=null,gwWorkOrigin=null;
 const gwFileStates={stored:'Gespeichert'},erpCaseSections=[['documents']],gwWorkReturnSync=()=>{},gwProcessCurrent={job_id:'job',steps:[{key:'proof'},{key:'order_number',done:true}]};
 const esc=x=>String(x).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;'),card=(title,body)=>'<h3>'+title+'</h3>'+body,mgHidden=(n,v)=>'<input type="hidden" name="'+n+'" value="'+v+'">';
 const ownerUuid=()=>true,ownerSessionCheck=async()=>{},orderDocClear=()=>{orderDocOpen=null},orderDocLoad=async(j,id,r)=>({job_id:j,document_id:id,revision:r,kind:'service_evidence',state:'draft',title:'Leistungsnachweis',body:'Testtext'});
 let pending,orderDocFocus='',records=[],writes=0,orderDocMail=null;
 const opField=()=>'',opArea=()=>'',erpNumberLabel=()=> 'Test',run=f=>pending=f();
 const ownerActionRpc=async(name,v)=>{
 if(name==='gw_erp_order_docs')return {draft_only:true,rows:records};
 writes++;
 if(name!=='gw_erp_order_doc_batch'||v.p_kinds.join()!=='service_evidence'||v.p_job!==opsCase)throw Error('Falscher Nachweis')
 return {recorded:true,draft_only:true,external_action:false,documents:[{document_id:'new',revision:'1'}]}}
 `
 const components=[line('const orderDocKinds='),line('const opButton='),line('function orderDocDeleteButton('),section('function orderDocSheet(','\n}').concat('\n}'),section('function orderDocPreviewPanel(','function gwProofPanel('),section('function erpSection(','function erpCaseNav('),section('function erpSwitchCaseTab(','let gwBankInput'),section('async function orderDocWrite','async function orderDocDelete'),section('function gwProofPanel','async function gwPortalSharePanel'),line('function gwStepDestination('),line("document.addEventListener('click',e=>{const el=e.target.closest('[data-gw-step-target]')")].join('\n')
 async function test(){
 const root=document.querySelector('main'),out=document.querySelector('output'),get=q=>root.querySelector(q)
 let opened=''
 root.addEventListener('click',e=>{if(e.target.dataset.action==='order_doc_open')opened=e.target.dataset.id})
 root.addEventListener('submit',e=>e.preventDefault())
 function choose(sel,val){const menu=get(sel);menu.value=val;menu.dispatchEvent(new Event('change',{bubbles:true}))}
 try{
 for(const width of [390,1180]){
 const check=(ok,name)=>{if(!ok)throw Error(width+' px · '+name);out.textContent+='\n✓ '+width+' px · '+name}
 root.style.width=width+'px'
 for(const count of [0,1,2,3]){
 opened='';erpCaseTab='process';orderDocOpen=null
 const rows=['offer','service_evidence','mediation_evidence'].slice(0,count+1).map((kind,i)=>({kind,title:'Dokument '+i,revision:'2',document_id:'d'+i,state:'draft'}))
 root.innerHTML='<button data-gw-step-target="proof">Nachweis</button>'+erpSection('documents',gwDocMenu('job',rows,[{filename:'Bild.png',state:'stored'}],[{title:'PDF',filename:'Anlage.pdf'}])+'<div hidden data-gw-choice="pdf-0">PDF</div><div hidden data-gw-choice="file-0">Bild</div>')+erpOrderDocsPanel({id:'job'},null,{draft_only:true,rows},count===3?{}:{order_number:'7'},null)
 records=[...rows].reverse();pending=null;writes=0;orderDocFocus='';
 get('[data-gw-step-target]').click()
 await pending
 if(count!==3){
 check(orderDocFocus==='gw-order-doc-preview'&&writes===(count===0?1:0),'Direkte Vorschau ohne doppelte Erstellung')
 const preview=document.createElement('div')
 preview.innerHTML=orderDocPreviewPanel('job',{})
 check(preview.textContent.includes('Testtext')&&preview.textContent.includes('Zur Abnahme')&&!!preview.querySelector('[name=operation][value=review]'),'Nachweis mit manueller Prüfung und Abnahmelink')
 }
 if(count===0){
 check(orderDocOpen?.document_id==='new','Neuen Entwurf öffnen')
 }
 if(count===1)check(orderDocOpen?.document_id==='d1','Vorhandenen Nachweis direkt öffnen')
 if(count===2){
 check(orderDocOpen?.document_id==='d2','Neueste Version bei mehreren Nachweisen')
 choose('#gw-proof-menu','1');check(opened==='d2|2','Zwischen Nachweisen wählen')
 for(const kind of ['file','pdf']){
 choose('#gw-doc-menu',kind+'-0')
 check(root.querySelectorAll('[data-gw-choice]:not([hidden])').length===1&&!get('[data-gw-choice="'+kind+'-0"]').hidden,kind==='file'?'Anhang auswählen':'PDF auswählen')
 }
 choose('#gw-doc-menu','doc-0');check(opened==='d0|2'&&!get('[data-gw-choice]:not([hidden])'),'Auftragsdokument wählen')
 }
 if(count===3)check(!!get('[data-gw-step-target=order_number]'),'Fehlende Auftragsnummer erkennen')
 }
 }
 out.textContent+='\nAlle Prüfungen erfolgreich.'
 }catch(err){out.textContent+='\nFehler · '+err.message}
 root.remove()
 }
 return {html:`<!doctype html><html lang="de"><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; form-action 'none'"><title>Gewerkora · R55.1</title><style>body{font:16px/1.6 system-ui;color:#113c43;margin:4vw}output{white-space:pre-line}main{position:absolute;left:-6000px}</style><h2>R55.1 · Dokumente mit lokalen Testdaten</h2><output>${revision}</output><main inert></main><script src="docs-test-${revision}.js"></script></html>`,js:setup+components+'\n;('+test.toString()+')()'}
}
