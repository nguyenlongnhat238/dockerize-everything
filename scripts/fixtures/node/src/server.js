import { createServer } from "node:http";
import { connect, QUEUE } from "./queue.js";
import { close, db, items } from "./store.js";

async function publish(job) {
  const connection = await connect();
  try {
    const channel = await connection.createConfirmChannel();
    await channel.assertQueue(QUEUE, { durable: true });
    channel.sendToQueue(QUEUE, Buffer.from(JSON.stringify(job)), { persistent: true });
    await channel.waitForConfirms();
  } finally {
    await connection.close();
  }
}

async function readJson(request) {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  return JSON.parse(Buffer.concat(chunks).toString() || "{}");
}

const routes = {
  "GET /healthz": async () => {
    await db.command({ ping: 1 });
    return [200, { status: "ok", uid: process.getuid() }];
  },
  "GET /items": async () => [200, await items.find({}, { projection: { _id: 0 } }).toArray()],
  "POST /items": async (request) => {
    const { name } = await readJson(request);
    await items.insertOne({ name });
    return [201, { name }];
  },
  "POST /jobs": async (request) => {
    const { name } = await readJson(request);
    await publish({ name });
    return [202, { queued: name }];
  },
};

const server = createServer(async (request, response) => {
  const route = routes[`${request.method} ${request.url}`];
  let status = 404;
  let body = { error: "not found" };
  if (route) {
    try {
      [status, body] = await route(request);
    } catch (error) {
      console.error(error);
      [status, body] = [500, { error: "internal error" }];
    }
  }
  response.writeHead(status, { "Content-Type": "application/json" });
  response.end(JSON.stringify(body));
});

server.listen(Number(process.env.PORT ?? 3000), "0.0.0.0", () => console.log("listening"));

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.once(signal, () => {
    console.log(`received ${signal}`);
    server.close(async () => {
      await close();
      process.exit(0);
    });
    server.closeIdleConnections();
  });
}
