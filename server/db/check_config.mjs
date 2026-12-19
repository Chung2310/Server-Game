import assert from "node:assert/strict";
import { parseEnv } from "node:util";
import { readConfig } from "./config.mjs";
import { MongoClient } from "mongodb";

const local = readConfig(parseEnv(`
    # Local connection
    MONGODB_URI=mongodb://localhost:27017/example?retryWrites=true
    MONGODB_USER=
    MONGODB_PASSWORD=
    MONGODB_AUTH_SOURCE=admin
    CLOUDINARY_CLOUD_NAME=sample
    CLOUDINARY_API_KEY=12345
    CLOUDINARY_API_SECRET="dummy#value"
`));
assert.deepEqual(local.cloudinary,{cloud_name:"sample",api_key:"12345",api_secret:"dummy#value"});
assert.deepEqual(local.mongodb.options,{});
const client = new MongoClient(local.mongodb.uri,local.mongodb.options);
assert.equal(client.db(local.mongodb.dbName).databaseName,"example");
await client.close();
const auth = readConfig({MONGODB_USER:"demo",MONGODB_PASSWORD:"a@b:/",MONGODB_AUTH_SOURCE:"users"});
assert.deepEqual(auth.mongodb.options,{auth:{username:"demo",password:"a@b:/"},authSource:"users"});
assert.equal(readConfig({MONGODB_USER:"demo"}).mongodb.options.authSource,"admin");
assert.equal(readConfig({MONGODB_DB:"legacy"}).mongodb.dbName,"legacy");
assert.equal(readConfig({MONGODB_URI:"mongodb://localhost:27017/newdb",MONGODB_DB:"legacy"}).mongodb.dbName,undefined);
console.log("DB CONFIG CHECK COMPLETE");
