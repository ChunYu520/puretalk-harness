// Node 24. Exercise the actual ArkTS methods without mounting the HarmonyOS view.
const { stripTypeScriptTypes } = require('node:module');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const assert = require('node:assert/strict');
const source = readFileSync(resolve(__dirname, '../../entry/src/main/ets/pages/Index.ets'), 'utf8');
const methods = source.slice(source.indexOf('  private finishPreview('), source.indexOf('  private cancelAttachmentPreparation('));
const queue = [], sent = [];
let state = 'failed', cross = false;
const api = {
  async call(endpoint, method) {
    if (method === 'session.history') return { state, canResume: true };
    assert.equal(method, 'session.preview');
    return cross ? { required: true, revision: 'approved', provider: 'second', model: 'test',
      history: [{ role: 'user', text: 'older message' }] } : { required: false };
  }
};
const Composer = Function('PureTalkLocalApi', 'mapOf', 'jsonString', 'jsonBool', 'asRecord', 'PureTalkShellBridge',
  'setTimeout', 'util', 'promptAction', 'hilog', stripTypeScriptTypes('class Composer {\n' + methods + '\n}\n') + 'return Composer')(
  api, (keys, values) => Object.fromEntries(keys.map((key, i) => [key, values[i]])),
  (obj, key) => obj[key], (obj, key) => obj[key], row => row,
  { send: (method, data) => { assert.equal(method, 'sendNativeDraft'); sent.push(JSON.parse(data)); } },
  callback => queue.push(callback), { generateRandomUUID: require('node:crypto').randomUUID },
  { showToast: ({message}) => { throw new Error(message); } }, { info() {} });

async function test() {
  const file = { id: 'file', name: 'sample.png', mediaType: 'image/png', bytes: 3, data: 'YWJj' };
  const page = Object.assign(new Composer(), {
    chrome: { sessionId: 'chat', ready: true }, modelOptions: [], preferences: {},
    getUIContext: () => ({ getFocusController: () => ({ clearFocus() {} }) }),
    attachmentTarget: () => true, prepareAttachment: async (_, f) => f, projectContext: async () => 'project text',
    sessionBlank: true, attachmentSendRevision: 0, composerText: 'draft text', attachment: file,
    watches: new Set(), switchedSessions: new Set(), failedPrompts: new Map(), submittedAttachments: new Map(), latestPrompt: new Map(),
    openPanel: kind => assert.equal(kind, 'confirm-context')
  });
  await page.sendComposer();
  assert.deepEqual(sent[0].attachment, file);
  page.composerText = '';
  page.attachment = undefined;
  await queue.shift()();
  assert.equal(page.composerText, 'draft text');
  assert.deepEqual(page.attachment, file);
  await page.sendComposer();
  assert.equal(sent[1].resume, true);
  assert.equal(sent[1].originalId, sent[0].requestId);
  assert.equal(sent[1].attachment, undefined);
  state = 'done';
  await queue.shift()();
  assert.equal(page.failedPrompt, undefined);
  page.retainFailedPrompt(sent[0]);
  assert.equal(page.failedPrompt, undefined);
  cross = true;
  for (const accept of [false, true]) {
    const pending = page.sendComposer();
    await new Promise(resolve => setImmediate(resolve));
    for (const text of ['older message', 'project text', 'sample.png', 'draft text']) {
      assert.ok(page.previewRows.join('\n').includes(text));
    }
    assert.equal(sent.length, 2);
    page.finishPreview(accept);
    await pending;
    assert.equal(sent.length, accept ? 3 : 2);
  }
  assert.equal(sent[2].previewRevision, 'approved');
  console.log('Composer simulation passed: restore text + attachment, resume, preview, cancel, approve.');
}
test().catch(error => { console.error(error); process.exitCode = 1; });
