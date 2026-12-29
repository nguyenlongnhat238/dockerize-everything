import { MongoClient } from "mongodb";
import { required } from "./config.js";

const client = new MongoClient(required("MONGODB_URI"), {
  auth: { username: required("MONGO_USER"), password: required("MONGO_PASSWORD") },
  serverSelectionTimeoutMS: 3000,
});

export const db = client.db();
export const items = db.collection("items");
export const close = () => client.close();
