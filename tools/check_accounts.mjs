import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { createInterface } from "node:readline";
const name = "p"+randomBytes(5).toString("hex");
const password = randomBytes(20).toString("hex");
async function run(...messages) {
  const child=spawn(process.execPath,["server/accounts.mjs","--test-match"]);
  const lines=createInterface({input:child.stdout})[Symbol.asyncIterator]();
  const replies=[];
  assert.equal(JSON.parse((await lines.next()).value).database,"ready");
  for(const msg of messages){
    child.stdin.write(JSON.stringify({name:"db"+name,password,id:1,...msg})+"\n");
    if(msg.op!=="score") replies.push(JSON.parse((await lines.next()).value));
  }
  child.stdin.end();
  const [status]=await once(child,"exit");
  assert.equal(status,0);
  return replies;
}
{
  await run({op:"register"},{op:"score",rows:[["db"+name,"win"]]});
  const [saved]=await run({op:"login"});
  assert.equal(saved.wins,1);
  assert(!("hash" in saved));
}
const socket=new WebSocket("ws://127.0.0.1:24581");
await once(socket,"open");
async function send(type,data){
  socket.send(JSON.stringify({v:2,type,...data}));
  const [event]=await once(socket,"message");
  return JSON.parse(event.data);
}
const initial=await send("account_register",{name,password});
assert.equal(initial.name,name);
assert.equal((await send("account_register",{name,password})).reason,"taken");
assert.equal((await send("account_login",{name,password:password+"bad"})).reason,"credentials");
const changed=await send("account_change",{token:initial.token,password,next:password+"2"});
assert.equal((await send("account_profile",{token:initial.token})).reason,"expired");
assert.equal((await send("account_login",{name,password})).reason,"credentials");
assert.equal((await send("account_profile",{token:changed.token})).name,name);
await send("account_logout",{token:changed.token});
assert.equal((await send("room_create",{map:0,hero:1,bots:[],token:changed.token})).reason,"expired");
socket.close();
console.log("ACCOUNT STORAGE AND SESSION CHECK COMPLETE");
