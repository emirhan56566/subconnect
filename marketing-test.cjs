const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
let board,db={rev:0,cases:[],state:{}};
const ctx={TextEncoder,URL,URLSearchParams,crypto:globalThis.crypto,location:new URL('https://example.org/'),customElements:{define:(k,c)=>board=new c()},HTMLElement:class{isConnected=true},structuredClone,FormData:class{constructor(f){return Object.entries(f)}},berlinDate:()=> '2026-12-18',esc:v=>String(v??'').replaceAll('<','&lt;'),ownerSessionCheck:async()=>{},ownerActionRpc:async(n,p)=>{if(p){assert.equal(p.p_rev,db.rev);db={...db,rev:db.rev+1,state:p.p_state}}return structuredClone(db)}};
vm.runInNewContext(fs.readFileSync('marketing.js','utf8'),ctx);
(async()=>{
 await board.connectedCallback();
 assert.equal(board.rev,1);
 for(let i=0;i<10;i++){board.page=i;board.draw();assert.ok(board.innerHTML.includes('Intern')||board.innerHTML.includes('Interne Planung'))}
 const ad=board.s.ads[1];board.draw('ads',ad.id);await board.save({...ad,status:'Online',start:'2026-12-01',external:'Test'});
 board.draw('costs');await board.save({name:'Test',amount:'25.50',ad:ad.id,date:'2026-12-18'});
 db.cases=[{id:'job',ord:'A-1',inquiry:'AN-1',ad:ad.id,created:'2026-12-18'}];
 board.page=0;await board.connectedCallback();assert.equal(board.s.leads.length,1);
 board.draw('leads','job');await board.save({...board.s.leads[0],revenue:'500',variable:'50'});
 assert.ok(board.innerHTML.includes('424,50'));assert.ok(board.innerHTML.includes('474,50'));
 assert.equal(board.s.leads.length,1);
 board.draw('leads');await assert.rejects(board.save({name:'Doppelt',job:'job'}),/bereits/);
 for(const k of ['config','plans','channels','ads','leads','tasks','assets','costs']) board.draw(k,board.s[k][0]?.id);
 console.log('Marketing checks passed');
})()
