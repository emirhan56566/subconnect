import {execFileSync} from 'node:child_process'
import {cpSync, existsSync, readFileSync, copyFileSync, mkdirSync,writeFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {join} from 'node:path'
import {gunzipSync} from 'node:zlib'
const cwd=fileURLToPath(new URL('.',import.meta.url))
export function buildScan390(out){
 const path=name=>join(cwd,'node_modules',name)
 const pins=JSON.parse(readFileSync(join(cwd,'package.json'))).dependencies
 if(!Object.entries(pins).every(([pkg,ver])=>existsSync(path(pkg+'/package.json'))&&JSON.parse(readFileSync(path(pkg+'/package.json'))).version===ver)){
  execFileSync('npm',['ci','--ignore-scripts','--no-fund','--no-audit','--omit=optional'],{cwd,stdio:'inherit'})
 }
 const dir=join(out,'reader390')
 mkdirSync(dir,{recursive:true})
 function copy(src,file=src.split('/').pop()){copyFileSync(path(src),join(dir,file))}
 for(const src of ['pdfjs-dist/build/pdf.min.mjs','pdfjs-dist/build/pdf.worker.min.mjs','tesseract.js/dist/tesseract.esm.min.js','tesseract.js/dist/worker.min.js',
 'tesseract.js-core/tesseract-core-lstm.wasm.js','tesseract.js-core/tesseract-core-simd-lstm.wasm.js',
 'tesseract.js/dist/tesseract.min.js.LICENSE.txt','tesseract.js/dist/worker.min.js.LICENSE.txt'])copy(src)
 cpSync(path('postal-mime/dist/esm'),join(dir,'mime'),{recursive:true})
 copy('postal-mime/LICENSE.txt','mime-license.txt')
 copy('fflate/esm/browser.js','zip600.mjs')
 copy('fflate/LICENSE','fflate-license.txt')
 copy('pdfmake/build/pdfmake.min.js')
 copy('pdfmake/build/vfs_fonts.js')
 copy('pdfmake/LICENSE','pdfmake-license.txt')
 copy('qrcode-generator/dist/qrcode.mjs')
 copy('tesseract.js/LICENSE.md','tesseract-license.txt')
 copy('pdfjs-dist/LICENSE','pdfjs-license.txt')
 copy('tesseract.js-core/LICENSE','tesseract-core-license.txt')
 writeFileSync(join(dir,'deu.traineddata'),gunzipSync(readFileSync(path('@tesseract.js-data/deu/4.0.0_best_int/deu.traineddata.gz'))))
 writeFileSync(join(dir,'NOTICE.txt'),'German language data via @tesseract.js-data/deu 1.0.0 · Tesseract tessdata_fast (Apache-2.0) https://github.com/tesseract-ocr/tessdata_fast\n'+JSON.stringify(pins))
}
