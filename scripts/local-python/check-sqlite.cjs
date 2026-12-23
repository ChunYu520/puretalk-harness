const assert = require('node:assert/strict');
const run = require('./check.cjs');
(async () => {
  const r = await run("import sqlite3\ndb=sqlite3.connect(':memory:')\ndb.execute('create table t(v int)')\ndb.execute('insert into t values(42)')\nprint(db.execute('select sum(v) from t').fetchone()[0])\ndb.close()");
  if (r.status === 'ok') {
    assert.equal(r.log.trim(),'42');
    const again = await run("import sqlite3\nprint(sqlite3.connect(':memory:').execute('select count(*) from sqlite_master').fetchone()[0])");
    assert.equal(again.log.trim(),'0');
    console.log('In-memory SQLite works, new run has no tables.');
  } else {
    assert.match(r.log,/No module named ['"]_?sqlite3/);
    console.log('SQLite unavailable in this bundled WASI runtime.');
  }
})().catch(e=>{console.error(e);process.exitCode=1});
