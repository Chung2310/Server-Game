import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { spawnSync } from "node:child_process";
import { MongoClient } from "mongodb";

// Only operate on a fresh local database, independent of server/db/.env.
const name="admin";
const password=randomBytes(3).toString("hex");
const database="arena_admin_test_"+randomBytes(12).toString("hex");
const uri="mongodb://127.0.0.1:27017/"+database;
const client=new MongoClient(uri,{serverSelectionTimeoutMS:3500});
const db=client.db();
function run(secret,requests=[],test=false) {
  const args=["server/accounts.mjs"];
  if(test) args.push("--test-match");
  const result=spawnSync(process.execPath,args,{
    env:{...process.env,MONGODB_URI:uri,MONGODB_USER:"",MONGODB_PASSWORD:"",
      ADMIN_USERNAME:"Admin",ADMIN_PASSWORD:secret},
    input:requests.map((r,i)=>JSON.stringify({id:i+1,name,password,...r})+"\n").join(""),
    encoding:"utf8",timeout:20000
  });
  assert.equal(result.status,0,result.stderr);
  assert(!result.stdout.includes(password));
  const replies=result.stdout.trim().split("\n").map(line=>JSON.parse(line));
  assert(replies.some(r=>r.database==="ready"));
  return replies.filter(r=>r.id);
}
try {
  await client.connect();
  const players=db.collection("players");
  run("");
  run("short");
  assert.equal(await players.countDocuments(),0);
  run(password,[],true);
  assert.equal(await db.collection("players_test").countDocuments(),0);
  const [login]=run(password,[{op:"login"}]);
  assert.equal(login.role,"admin");
  assert(!("hash" in login));
  const row=await players.findOne({name});
  assert.equal(row.role,"admin");
  assert(!("password" in row));
  const [changed]=run(password,[{op:"change",next:password+"2"}]);
  assert.equal(changed.role,"admin");
  assert.equal(run(password,[{op:"login"}])[0].error,"credentials");
  assert.equal(run(password,[{op:"login",password:password+"2"}])[0].role,"admin");
  await players.deleteOne({_id:row._id});
  assert.equal(run("",[{op:"register",role:"admin"}])[0].role,"player");
  assert.equal(run(password+"3",[{op:"login"}])[0].role,"player");
  console.log("ADMIN CHECK COMPLETE");
} finally {
  try { await db.dropDatabase(); } finally { await client.close(); }
}
