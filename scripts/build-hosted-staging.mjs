// Static build for a dedicated staging hostname. Never publish the repository root.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
const root = fileURLToPath(new URL('../', import.meta.url));
const out = join(root, 'staging-public');
const project = 'https://oyyvkppkqtermfzqbbeb.supabase.co';
const key = (process.env.GW_PUBLIC_SUPABASE_KEY || '').trim();
if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) {
  throw new Error('Set GW_PUBLIC_SUPABASE_KEY to the staging Publishable Key only.');
}
mkdirSync(out, { recursive: true });
const html = readFileSync(join(root, 'marketplace-staging.html'), 'utf8');
if (!html.includes('noindex,nofollow')) throw new Error('Missing staging robots directive');
const csp = "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src " + project + "; img-src 'self' data:; base-uri 'none'; form-action 'none'; object-src 'none'";
const page = html.replace('<meta charset="utf-8">', '<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="' + csp + '">');
if (page === html) throw new Error('Cannot apply staging CSP');
writeFileSync(join(out,'index.html'), page);
writeFileSync(join(out,'marketplace-staging.html'), page);
writeFileSync(join(out,'marketplace-staging.js'),readFileSync(join(root,'marketplace-staging.js')));
writeFileSync(join(out,'marketplace-staging-config.js'),'window.GW_V2_CONFIG=Object.freeze('+JSON.stringify({enabled:true,url:project,publishableKey:key,cloud:true,hosted:true})+');\n');
writeFileSync(join(out,'robots.txt'),'User-agent: *\nDisallow: /\n');
console.log('Built dedicated Gewerkora staging frontend (five public files).');
