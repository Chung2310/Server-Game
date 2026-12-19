import assert from "node:assert/strict";
import { once } from "node:events";
import { setTimeout as sleep } from "node:timers/promises";

async function client() {
  const ws = new WebSocket(process.argv[2] ?? "ws://127.0.0.1:24580");
  const queue = [];
  ws.onmessage = e => queue.push(JSON.parse(e.data));
  await once(ws, "open");
  return {
    send(type, fields = {}) { ws.send(JSON.stringify({v:2,type,...fields})); },
    async read(type) {
      const until = Date.now()+15000;
      while (Date.now()<until) {
        const msg = queue.shift();
        if (!msg) { await sleep(10); continue; }
        if (msg.type===type) return msg;
        if (msg.type==="room_error" || msg.type==="account_error") throw Error(msg.reason);
      }
      throw Error("Timed out: "+type);
    },
    close() { ws.close(); }
  };
}

async function match(map, bots) {
  const a=await client(), b=await client();
  a.send("room_create",{hero:1,map,bots});
  const {code}=await a.read("room_seat");
  assert.match(code,/^[A-HJ-NP-Z2-9]{6}$/);
  b.send("room_join",{code,hero:1,slot:3});
  assert.equal((await b.read("room_error")).reason,"duplicate");
  b.send("room_join",{code,hero:2,slot:3});
  assert.equal((await b.read("room_seat")).slot,3);
  const state=await b.read("room_state");
  b.send("room_map",{code,map:1,rev:state.rev});
  assert.equal((await b.read("room_error")).reason,"owner");
  a.send("room_start",{code,rev:1});
  assert.equal((await a.read("room_error")).reason,"stale");
  a.send("room_start",{code,rev:state.rev});
  assert.equal((await a.read("room_error")).reason,"ready");
  b.send("room_ready",{code,ready:true,rev:state.rev});
  const {rev}=await b.read("room_state");
  a.send("room_start",{code,rev});
  for (const c of [a,b]) {
    assert.equal((await c.read("match_start")).map,map);
    c.send("loaded",{code});
  }
  const first=await a.read("snapshot");
  assert.equal(first.units.some(u=>u.id==="3"),map!==3);
  if (map===3) assert.equal(first.units.filter(u=>u.kind==="tower").length,4);
  const start=first.units.find(u=>u.id==="0");
  a.send("input",{code,x:1,z:0,dx:0,dz:-1,attack:false,block:false,hp:9999});
  b.send("input",{code,x:0,z:0,dx:0,dz:1,attack:false,block:true});
  let moved=false,block=false;
  for (let i=0;i<6;i++) {
    const u=(await a.read("snapshot")).units.find(u=>u.id==="0");
    moved ||= u.x-start.x>.15;
    assert.ok(u.hp<=start.hp);
    block ||= (await b.read("snapshot")).units.find(u=>u.id==="3").block;
  }
  assert.ok(moved && block,JSON.stringify({moved,block}));
  a.send("action",{code,slot:1,dx:0,dz:-1});
  let effect=false;
  for(let i=0;i<25 && !effect;i++)
    effect=(await a.read("snapshot")).events.some(([id,skill])=>id===0 && skill===0);
  assert.ok(effect);
  b.close();
  assert.equal((await a.read("room_error")).reason,"closed");
  a.close();
  console.log("OK map",map);
}

await Promise.all([match(0,[]),match(3,[{slot:2,hero:4,difficulty:3}])]);
await match(2,[{slot:4,hero:5,difficulty:1}]);
await match(1,[]);

async function finishDuel() {
  const a=await client(), b=await client();
  let identity={};
  if(process.argv[2]==="ws://127.0.0.1:24581"){
    const name="t"+crypto.randomUUID().slice(0,8);
    a.send("account_register",{name,password:crypto.randomUUID()});
    identity.token=(await a.read("account_ok")).token;
  }
  a.send("room_create",{hero:1,map:0,bots:[],...identity});
  const {code}=await a.read("room_seat");
  b.send("room_join",{code,hero:2,slot:3});
  const state=await b.read("room_state");
  b.send("room_ready",{code,ready:true,rev:state.rev});
  const {rev}=await b.read("room_state");
  a.send("room_start",{code,rev});
  for(const c of [a,b]) {
    await c.read("match_start");
    c.send("loaded",{code});
  }
  let gap=10;
  const timer=setInterval(()=>{
    a.send("input",{code,x:0,z:gap>1.7?-1:0,dx:0,dz:-1,attack:true,block:false});
    b.send("input",{code,x:0,z:0,dx:0,dz:1,attack:false,block:false});
  },100);
  try {
    for (let i=0;i<600;i++) {
      const snap=await a.read("snapshot");
      const hero=snap.units.find(u=>u.id==="0"), target=snap.units.find(u=>u.id==="3");
      gap=hero.z-target.z;
      if(target.hp<target.max*.4) break;
    }
    const [left,right]=await Promise.all([a.read("result"),b.read("result")]);
    assert.equal(left.outcome,"win");
    assert.equal(right.outcome,"loss");
    if(identity.token){
      clearInterval(timer);
      const fresh=await client();
      fresh.send("account_profile",identity);
      assert.equal((await fresh.read("account_ok")).wins,1);
      fresh.close();
      console.log("OK online account victory");
    }
    console.log("OK server victory and defeat");
  } finally {
    clearInterval(timer);
    a.close();
    b.close();
  }
}
await finishDuel();
