const vm=require('vm'),assert=require('assert/strict'),fs=require('fs')
const html=fs.readFileSync('Gewerkora-R81-Rollenvergleich.html','utf8')
function node(tag){return {tag,style:{setProperty(){}},dataset:{},children:[],setAttribute(){},add(){},replaceChildren(){this.children=[]},append(...a){this.children.push(...a)},querySelector(){return null},scrollIntoView(){}}}
const ids={},get=k=>ids[k]??=node(k)
const ctx=vm.createContext({document:{addEventListener(){},getElementById:get,querySelector:get,createElement:node,body:node('body')},Option:function(){},setTimeout(){},clearTimeout(){}})
get('role').value='Inhaber'
vm.runInContext(html.split('<script>')[1].split('</script>')[0],ctx)
const data=vm.runInContext('data',ctx)
let preview=0,count=0
for(const [r,s] of Object.entries(data)){
 get('role').value=r;get('role').onchange()
 for(const b of get('nav').children){b.onclick();assert(get('view').children.length>=2);preview++}
}
const app=vm.createContext({...ctx})
vm.runInContext(fs.readFileSync('app.js','utf8'),app)
for(const [r,s] of Object.entries(data)){
 app.snap=s;vm.runInContext('state=snap;draw()',app)
 for(const b of get('nav').children){
 b.onclick()
 assert(get('#view').children.length>1)
 count++
 }
}
console.log('DOM-Testdouble · '+preview+' Vorschauansichten und '+count+' App-Ansichten in fünf Rollen aufgebaut')
