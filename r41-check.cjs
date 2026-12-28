// Generate isolated rollback scripts, never connect to a production database.
const fs=require('node:fs'),cp=require('node:child_process'),path=require('node:path')
const dir=fs.mkdtempSync(path.join(require('node:os').tmpdir(),'gw41-'))
function write(file,sql){
 if(!/rollback;\s*$/i.test(sql)||/__ROLES__/.test(sql))throw Error(file)
 fs.writeFileSync(path.join(dir,file),sql)
}
for(let n=1;n<=20;n++)write('case-'+n+'.sql',cp.execFileSync(process.execPath,['scripts/check-standard.cjs',String(n)],{encoding:'utf8'}))
write('roles.sql',cp.execFileSync(process.execPath,['scripts/role-check.cjs'],{encoding:'utf8'}))
write('exceptions.sql',fs.readFileSync('scenarios.sql','utf8'))
console.log(dir)
