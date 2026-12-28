'use strict';
const {createMarketplace,runMarketplaceTests}=require('./marketplace-core.js');
const fs=require('node:fs');
const count=runMarketplaceTests(createMarketplace);
const html=fs.readFileSync(__dirname+'/marketplace-preview.html','utf8');
for(const match of html.matchAll(/<script>([\s\S]*?)<\/script>/g))new Function(match[1]);
console.log(count+' core workflow tests passed; inline UI JavaScript parses.');
