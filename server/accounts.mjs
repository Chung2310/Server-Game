// Private child process of the game server. One JSON message per pipe line.
import { connect } from "./db/store.mjs";
import { config } from "./db/config.mjs";
import { randomBytes, scrypt, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";
import { createInterface } from "node:readline";

const test=process.argv.includes("--test-match");
let db;
async function open() {
  let store;
  try {
    store=await connect(test);
    if(!test && config.admin.password) await seedAdmin(store);
    send(0,{database:"ready"});
    return store;
  } catch(error) {
    db=undefined;
    send(0,{database:store ? "admin initialization failed" : "connection failed"});
    if(store) await store.close();
    throw error;
  }
}
const derive = promisify(scrypt);
const hash = (pwd,salt) => derive(pwd,salt,32,{N:131072,r:8,p:1,maxmem:160*1024*1024});
const allowed = pwd => typeof pwd==="string" && [...pwd].length>=6 && Buffer.byteLength(pwd)<=128 && !pwd.includes("\0");
const send = (id,data) => process.stdout.write(JSON.stringify({id,...data})+"\n");
const dummy = randomBytes(16);
let busy = 0;

const validName = name => typeof name==="string" && /^[a-z0-9_]{3,16}$/.test(name);
async function seedAdmin(store) {
  const {name,password}=config.admin;
  if(!validName(name) || !allowed(password)) {
    send(0,{database:"invalid ADMIN_USERNAME or ADMIN_PASSWORD; admin creation skipped"});
    return;
  }
  let existing=await store.get(name);
  if(!existing) {
    const salt=randomBytes(16);
    if(await store.add(name,salt,await hash(password,salt),"admin")) return;
    // Another server may have inserted the same name during hashing.
    existing=await store.get(name);
  }
  if(existing?.role!=="admin")
    send(0,{database:"ADMIN_USERNAME already belongs to a player; admin creation skipped"});
}

async function account(m) {
  const {id,name,op,password}=m;
  const store=await (db ??= open());
  if(op==="score") return store.score(m.rows);
  if(!validName(name))
    return send(id,{error:"name"});
  if(op==="progress"){
    const {player,conflict}=await store.saveProgress(name,m.progress);
    const {wins,losses,draws,progress}=player;
    return send(id,{name,wins,losses,draws,progress,conflict});
  }
  const row=await store.get(name);
  if(op!=="profile"){
    if(!allowed(password) || (op==="change" && !allowed(m.next)))
      return send(id,{error:"password"});
    if(busy>=2) return send(id,{error:"busy"});
    busy++;
    try {
      if(op==="register"){
        const salt=randomBytes(16);
        const key=await hash(password,salt);
        if(!await store.add(name,salt,key)) return send(id,{error:"taken"});
      } else {
        const key=await hash(password,row?.salt ?? dummy);
        if(!row || !timingSafeEqual(key,row.hash)) return send(id,{error:"credentials"});
        if(op==="change"){
          const salt=randomBytes(16);
          const updated=await hash(m.next,salt);
          if(!await store.change(name,key,salt,updated)) return send(id,{error:"credentials"});
        } else if(!timingSafeEqual(key,(await store.get(name)).hash)) return send(id,{error:"credentials"});
      }
    } finally { busy--; }
  }
  const {wins,losses,draws,progress={},role}=await store.get(name);
  send(id,{name,wins,losses,draws,progress,role:role==="admin" ? "admin" : "player"});
}

// A profile requested immediately after a match must include its result.
let scores=Promise.resolve();
const active=new Set();
db=open();
db.catch(()=>{});
for await(const line of createInterface({input:process.stdin})) {
  const m=JSON.parse(line);
  const task=scores.then(()=>account(m)).catch(()=>{
    if(m.op==="score") send(0,{database:"score write failed"});
    else send(m.id,{error:"storage"});
  });
  if(m.op==="score") scores=task;
  active.add(task);
  task.finally(()=>active.delete(task));
}
await Promise.all(active);
if(db) await (await db.catch(()=>null))?.close();
