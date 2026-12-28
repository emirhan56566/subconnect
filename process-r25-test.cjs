const vm=require('node:vm'),fs=require('node:fs'),assert=require('node:assert/strict');
const env={berlinDate:()=> '2026-12-20',esc:v=>String(v??'').replaceAll('<','&lt;'),gwCaseDate:v=>v,mgHidden:()=>''};
vm.runInNewContext(fs.readFileSync('process-r25.js','utf8'),env);
for(const [state,x] of Object.entries({done:{done:true},active:{task:{}},customer:{waiting:true,note:'Kunde · Angebot'},partner:{waiting:true,note:'Fachbetrieb · Angebot'},blocked:{pilot_block:true},review:{stale:true},idle:{},exempt:{done:true,exempt:true}})){
 assert.equal(env.gwQState(x),state);assert.match(env.gwQIcon(x),/background:#/);
}
assert.match(env.gwQLabel({waiting:true,due_on:'2026-12-19'}),/überfällig/);
assert.match(env.gwQPanel({pilot:true},{key:'invoice'}),/Prüfung angefordert/);
assert.match(env.gwQPanel({quality:{final:{data:{feedback:'<script>'}}}},{key:'report'}),/&lt;script>/);
assert.match(env.gwQPanel({},{key:'proof'}),/disabled/);
assert.match(env.gwQPanel({schedule:{start_on:'2026-12-01',end_on:'2026-12-03'}},{key:'proof'}),/Tatsächlicher Beginn/);
console.log('R25 status and form checks passed');
