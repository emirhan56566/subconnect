const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const src=fs.readFileSync(require('node:path').join(__dirname,'..','marketplace-staging.js'),'utf8');
const extracted=src.slice(src.indexOf('const erpCaseJumpTargets='),src.indexOf('async function erpCommissionPanel('));
const focusable=()=>({matches:()=>true,focus(){this.focused=true},scrollIntoView(){this.scrolled=true}});
const kind={value:'phone'}, date=focusable(), work=focusable(), partner=focusable();
const dateForm={elements:{namedItem:n=>({kind,date})[n]}};
const section=kind=>({dataset:{erpCaseSection:kind},querySelector:()=>null});
const overview=section('overview'),communication=section('communication'),partners=section('partners');
const elements=new Map([
 ['form[data-form="ops:case_save"] [name="next_action"]',work],
 ['form[data-form="ops:candidate_add"] [name="name"]',partner],
 ['form[data-form="erp_case_write"]:has([name="operation"][value="entry"])',dateForm]
]);
const sections=[overview,communication,partners];
const document={querySelector:s=>elements.get(s)||sections.find(t=>s==='[data-erp-case-section="'+t.dataset.erpCaseSection+'"]'),querySelectorAll:s=>s==='[data-erp-case-section]'?sections:[]};
const esc=s=>String(s??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const sandbox={document,esc,card:(title,html)=>title+html,erpSection:(k,html)=>k+html,
  opsCase:'test',erpCaseTab:'all',erpCaseSections:['all','overview','communication','partners'].map(k=>[k,k]),
  opsStages:{new:'Neu',research:'Recherche',followup:'Wiedervorlage'}};
const api=vm.runInContext(extracted+';({erpCaseActionBar,erpCaseJump,erpIntakeSamplePdf,erpIntakeSamplePanel})',vm.createContext(sandbox));
const text=api.erpCaseActionBar({}, {name:'<Test>'},{stage:'new',followup_on:'2026-12-20'},[{name:'Elektro Muster',status:'shortlisted'}]);
assert.match(text,/Als Nächstes/);assert.match(text,/20\.12\.2026/);assert.match(text,/&lt;Test&gt;/);assert.match(text,/Elektro Muster/);
assert.match(text,/Bedarf der Anfrage klären/);assert.match(text,/Vorschlag/);
const user=api.erpCaseActionBar({pilot:true},{},{stage:'research',next_action:'Telefonisch nachfassen'},[]);
assert.match(user,/Telefonisch nachfassen/);assert.doesNotMatch(user,/data-erp-case-jump="finance"/);assert.doesNotMatch(user,/Vorschlag/);
api.erpCaseJump('appointment');assert.equal(kind.value,'appointment');assert.ok(date.focused&&date.scrolled);
assert.equal(communication.hidden,false);assert.equal(overview.hidden,true);
api.erpCaseJump('partner');assert.ok(partner.focused);assert.equal(partners.hidden,false);
api.erpCaseJump('work');assert.ok(work.focused);assert.equal(overview.hidden,false);
assert.match(api.erpIntakeSamplePanel({}),/Musterentwurf/);assert.equal(api.erpIntakeSamplePanel({pilot:true}),'');
const pdf=api.erpIntakeSamplePdf();assert.ok(pdf.startsWith('%PDF-1.4'));assert.match(pdf,/DEMO-001/);
console.log('Auftragsakte: phasenabhängige Vorschläge, Termin, Betrieb, Bearbeitung, Fiktion und Pilotgrenzen geprüft.');
