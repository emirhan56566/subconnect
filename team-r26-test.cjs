const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const src=fs.readFileSync('team-r26.js','utf8'),built=fs.readFileSync('staging-public/marketplace-staging.js','utf8')
assert.ok(built.includes(src))
assert.equal((built.match(/<gw-team/g)||[]).length,2)
assert.ok(built.includes("!['r26_jobs','r26_team'"))
const c={HTMLElement:class{},customElements:{define(n,C){c.T=C}},esc:s=>s.replaceAll('<','&lt;'),berlinDate:()=> '2026-12-20'}
vm.runInNewContext(src.replace("customElements.define('gw-team',Team)","Object.assign(globalThis,{faq,steps,roles,recommend});customElements.define('gw-team',Team)"),c)
assert.equal(c.steps.length,35);assert.equal(Object.keys(c.roles).length,17)
assert.notDeepEqual(c.recommend('Vertrieb'),c.recommend('Buchhaltung'))
assert.ok(c.faq.length>=250)
const t=new c.T,me={name:'<test>',uid:'e',active:true,cfg:{role:'Auftragsmanagement',rights:c.recommend('Auftragsmanagement')}}
Object.assign(t,{accountSection:0,me,names:{e:me.name},o:{actor:'e',owner:true,leader:true,people:[me],queue:[],presets:[],banks:[],history:[],assignments:[],jobs:[{id:'a',title:'Test'}],files:[]},case:{fields:{},steps:c.steps.map(([ord,p,t,key,title,guide])=>({ord:+ord,key,title,guide,right:'direct'}))}})
for(let page of ['people','team','jobs','learn','help'])assert.ok(!t[page]().includes('<test>'))
for(let i=0;i<5;i++){t.accountSection=i;assert.ok(t.profile().includes(['Vollständiger Name','Kontoinhaber','Geschäftsanschrift','Vertraulich einreichen','Passwort wiederholen'][i]))}
t.job='a';assert.ok(t.jobs().includes('Vorgang mit Titel'))
for(let r in c.roles)assert.equal(c.recommend(r).length,35)
console.log(c.faq.length+' FAQ · 17 Rollen · 35 Schritte · 5 Kontoseiten geprüft')

