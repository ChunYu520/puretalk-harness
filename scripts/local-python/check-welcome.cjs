const fs = require('node:fs');
const assert = require('node:assert/strict');
const {stripTypeScriptTypes} = require('node:module');
const read = p => fs.readFileSync('entry/src/main/ets/'+p+'.ets','utf8');
const src = (read('kuikly/native/DshJson')+'\n'+read('hds/ProviderWelcome').split('@Component')[0])
  .replace(/^import .*$/gm,'').replaceAll('export ','');
let configured = '', queried = [];
const check = Function('PureTalkLocalApi', stripTypeScriptTypes(src)+'\nreturn needsProvider')({
  async call(endpoint, method, args) {
    if(method==='settings.describe') return {namespaces:[
      {ns:'llm-pi-ai',value:{providers:{demo:{apiKeyEnv:'CUSTOM_REF'}}}},
      {ns:'llm-deepseek-api-key',value:{apiKeyEnv:'OFFICIAL_REF'}}
    ]};
    assert.equal(method,'credentials.describe');
    queried = args.refs;
    return {credentials:Object.fromEntries(queried.map(name=>[name,{configured:name===configured}]))};
  }
});
(async()=>{
  assert.equal(await check({}),true);
  assert.deepEqual(queried.sort(),['CUSTOM_REF','DEEPSEEK_API_KEY','OFFICIAL_REF']);
  for (const ref of queried) {
    configured = ref;
    assert.equal(await check({}),false);
  }
  console.log('Provider guide selection passed: empty, official and custom refs');
})().catch(e=>{console.error(e);process.exitCode=1});
