const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs')
const read=f=>fs.readFileSync(f,'utf8')
const built=read('staging-public/marketplace-staging.js'),classes={},root={innerHTML:''}
const ctx={profile:{owner:true},token:'test',HTMLElement:class{isConnected=true;querySelector(){return root}hasAttribute(){return false}},customElements:{define(n,C){classes[n]=C}},esc:s=>String(s??'').replaceAll('<','&lt;'),berlinDate:()=> '2026-12-20',opButton:()=>'',erpApps:[],location:new URL('https://example.invalid'),URLSearchParams,gwInviteProfiles:null,document:{createElement(){return {}},head:{append(){}},addEventListener(){}}}
for(let file of ['work27.js','portal27.js','team-r26.js','marketing.js']){let s=read(file);assert.ok(built.includes(s));vm.runInNewContext(s,ctx)}
for(let key of ['<gw-hub','data-save530','data-restore530','data-questions530','questions530(projectDraft)','data-results27','fileSummary27(x.rows)','erp_hub27'])assert.ok(built.includes(key),key)
const me={actor:'a',owner:true},t=new classes['gw-team']()
t.o=me;t.knowledge=[];t.search('Reklamtion');assert.ok(t.hits.length)
t.search('Kennwort');assert.ok(t.hits.some(r=>r[1].includes('Passwort')))
assert.equal(vm.runInNewContext('trades27.length',ctx),18)
assert.equal(ctx.hints27('Betreff: AU-2026-000001\nBetrag 85,12 EUR').amount,'85,12 EUR')
assert.ok(ctx.checkIban27('DE89 3704 0044 0532 0130 00'))
assert.ok(!ctx.checkIban27('DE88 3704 0044 0532 0130 00'))
let m={ads:[{id:'one',external:'AD'}],costs:[]}
assert.equal(ctx.parseCosts27('2026-12-20;AD;25,70;B1',m)[0].amount,25.7)
assert.throws(()=>ctx.parseCosts27('2026-12-20;AD;25,70;B1\n2026-12-20;one;25,70;B1',m))
assert.throws(()=>ctx.parseCosts27('2026-02-31;AD;25,70;B1',m))
const hub=new classes['gw-hub'](),j={id:'j',ref:'AN-2026-000001',title:'<b>Test',activity:'2026-12-01',deadline:'2026-12-12',kind:'sos',stage:'new'}
const overview={cases:[j],checks:[],reminders:[],bills:[{num:'Test',gross:10000,paid:4900,due:'2026-12-01',job:'j'}],team:[],files:0,queue:0,questions:0,invites:0}
const detail={offers:[],progress:[{title:'Kontaktdaten',ord:3,guide:'Prüfen'}],records:[],firms:[],duplicates:[],history:[]}
ctx.work27=async op=>op==='overview'?overview:detail
;(async()=>{Object.assign(hub,{filter:'all',page:'today',q:''})
 await hub.load();assert.ok(j.flags.late&&j.flags.sleep&&j.flags.sos)
 assert.ok(!root.innerHTML.includes('<b>Test'))
 for(let p of ['today','crm','prefs','team','cash','mail']){hub.page=p;hub.draw();assert.ok(hub.innerHTML.length>100)}
 assert.equal(hub.bills()[0].left,5100)
 hub.job='j';await hub.load();assert.ok(hub.innerHTML.includes('Nachträge'));assert.ok(!hub.innerHTML.includes('<b>Test'))
 console.log('R27: Übersicht, Fristen, Akten, Testzahlungen, FAQ, Importe, IBAN und 18 Gewerke OK')
})().catch(err=>{console.error(err);process.exitCode=1})
