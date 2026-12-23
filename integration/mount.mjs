import {readFileSync} from 'node:fs'
import {join} from 'node:path'
export const uiVersion='R140'
export function integrate(root){
 const read=p=>readFileSync(join(root,p),'utf8')
 const html=read('r81/index.html').replace('R81 · LOKAL',uiVersion+' · Testbetrieb')
 const style=html.match(/<style>([\s\S]*?)<\/style>/)[1].replaceAll('body',':host')
 const layout='<style>'+style+':host{display:block;margin:12px 0}main{padding:10px}header{border-radius:12px}#scope{padding:12px 0}#scope button{margin:4px}'+read('integration/panel90.css')+'</style>'+html.split('</style>')[1].split('<script')[0]
 const original=read('r81/app.js')
 const from=original.indexOf('async function request('),end=original.indexOf('async function act('),last=original.indexOf("$('#unlock').onsubmit")
 if(from<0||end<=from||last<=end)throw Error('R81 mount contract changed')
 const client=(original.slice(0,from)+original.slice(end,last))
  .replaceAll('document.querySelector','root81.querySelector')
  .replace('document.body.style','host.style')
  .replace(' draw()\n if(op', ' draw();context81()\n if(op')
  .replace('if(rows?.length){','if(rows?.length){if(job&&profile?.owner)lv81(rows,box);')
  .replace('box.append(form)','form.dataset.operation=op;box.append(form)')
  .replace(" if(id==='job')input.placeholder", " if(id==='job'&&job){input.value=state.context.code;input.readOnly=true}\n if(id==='job')input.placeholder")
  .replace('if(!tabs.includes(page))page=tabs[0]',"if(!tabs.length){$('#view').textContent='Keine freigegebenen Zusatzfunktionen für diese Akte.';return}if(!tabs.includes(page))page=tabs[0]")
  .replace("replaceChildren();draw()}\n const nav","replaceChildren();draw();context81()}\n const nav")
 return read('integration/component.js').replace('/*UI_VERSION*/',()=>JSON.stringify(uiVersion)).replace('/*LAYOUT*/',()=>JSON.stringify(layout)).replace('/*CLIENT*/',()=>client)
}
