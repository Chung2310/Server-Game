import { MongoClient } from "mongodb";
import { config } from "./config.mjs";

export async function connect(test) {
  const { uri, dbName, options } = config.mongodb;
  const client = new MongoClient(uri, {
    ...options,
    appName: "SpellboundArena",
    promoteBuffers: true,
    maxPoolSize: 8,
    serverSelectionTimeoutMS: 3500,
    socketTimeoutMS: 5000
  });
  try {
    const players = client.db(dbName).collection(test ? "players_test" : "players");
    await players.createIndex({name:1}, {unique:true});
    if (test) await players.createIndex({expiresAt:1}, {expireAfterSeconds:0});
    return {
      close: () => client.close(),
      get: name => players.findOne({name}),
      async add(name,salt,hash,role="player") {
        const doc={name,salt,hash,wins:0,losses:0,draws:0,createdAt:new Date()};
        if(role==="admin") doc.role="admin";
        if(test) doc.expiresAt=new Date(Date.now()+3600000);
        try {
          await players.insertOne(doc);
          return true;
        } catch (error) {
          if(error.code===11000) return false;
          throw error;
        }
      },
      async saveProgress(name,progress) {
        const previous=progress.rev-1;
        const filter=previous===0 ? {name,$or:[{"progress.rev":0},{progress:{$exists:false}}]} :
          {name,"progress.rev":previous};
        const saved=await players.findOneAndUpdate(filter,{$set:{progress}},{returnDocument:"after"});
        const player=saved ?? await players.findOne({name});
        return {player,conflict:!saved && player.progress?.last!==progress.last};
      },
      async change(name,oldHash,salt,hash) {
        const result=await players.updateOne({name,hash:oldHash},{$set:{salt,hash}});
        return result.matchedCount===1;
      },
      async score(rows) {
        const result=await players.bulkWrite(rows.map(([name,outcome])=>({
          updateOne:{filter:{name},update:{$inc:{
            wins:+(outcome==="win"),losses:+(outcome==="loss"),draws:+(outcome==="draw")
          }}}
        })));
        if(result.matchedCount!==rows.length) throw Error("Missing player");
      }
    };
  } catch(error) {
    await client.close();
    throw error;
  }
}
