// Static build for a dedicated staging hostname. Never publish the repository root.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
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
const csp = "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src " + project + "; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-src blob:; object-src 'none'";
const script = readFileSync(join(root,'marketplace-staging.js'));
const revision = createHash('sha256').update(html).update(script).digest('hex').slice(0,16);
const release = '2026-12-16-R20';
const scriptFile = 'marketplace-staging-' + revision + '.js';
if (!html.includes('src="marketplace-staging.js"')) throw new Error('Missing staging script tag');
const page = html.replace('<meta charset="utf-8">', '<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="' + csp + '">').replace('src="marketplace-staging.js"','src="'+scriptFile+'"').replace('</head>','<meta name="gw-release" content="'+release+'-'+revision+'"></head>');
if (page === html) throw new Error('Cannot apply staging CSP');
writeFileSync(join(out,'index.html'), page);
writeFileSync(join(out,'marketplace-staging.html'), page);
writeFileSync(join(out,'marketplace-staging.js'),script);
writeFileSync(join(out,scriptFile),script);
// A new entry path bypasses old cached HTML as well as old cached JS.
writeFileSync(join(out,'erp-20261214-r3.html'),page);
writeFileSync(join(out,'erp-20261214-r4.html'),page);
writeFileSync(join(out,'erp-20261215-r5.html'),page);
writeFileSync(join(out,'erp-20261215-r6.html'),page);
writeFileSync(join(out,'erp-20261215-r7.html'),page);
writeFileSync(join(out,'erp-20261215-r8.html'),page);
writeFileSync(join(out,'erp-20261216-r9.html'),page);
writeFileSync(join(out,'erp-20261216-r10.html'),page);
writeFileSync(join(out,'erp-20261216-r11.html'),page);
writeFileSync(join(out,'erp-20261216-r12.html'),page);
writeFileSync(join(out,'erp-20261216-r13.html'),page);
writeFileSync(join(out,'erp-20261216-r14.html'),page);
writeFileSync(join(out,'erp-20261216-r15.html'),page);
writeFileSync(join(out,'erp-20261216-r16.html'),page);
writeFileSync(join(out,'erp-20261216-r17.html'),page);
writeFileSync(join(out,'erp-20261216-r18.html'),page);
writeFileSync(join(out,'erp-20261216-r19.html'),page);
writeFileSync(join(out,'erp-20261216-r20.html'),page);
writeFileSync(join(out,'marketplace-staging-config.js'),'window.GW_V2_CONFIG=Object.freeze('+JSON.stringify({enabled:true,url:project,publishableKey:key,cloud:true,hosted:true})+');\n');
writeFileSync(join(out,'robots.txt'),'User-agent: *\nDisallow: /\n');
console.log('Built dedicated Gewerkora staging frontend (versioned assets and independent release entry).');
