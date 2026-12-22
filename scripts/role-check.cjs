const fs=require('node:fs'),vm=require('node:vm')
const c={HTMLElement:class{},customElements:{define(){}},esc:String}
vm.runInNewContext(fs.readFileSync('team-r26.js','utf8'),c)
const roles=c.gwInviteProfiles.roles.map(role=>({role,rights:c.gwInviteProfiles.recommend(role)}))
if(roles.length!==17)throw Error('Rollenanzahl')
console.log(fs.readFileSync('role-check.sql','utf8').replace('__ROLES__',()=>JSON.stringify(roles).replaceAll("'","''")))
