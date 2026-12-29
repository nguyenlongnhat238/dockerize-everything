import { connect, QUEUE } from "./queue.js";
import { close, items } from "./store.js";

const connection = await connect();
const channel = await connection.createChannel();
await channel.assertQueue(QUEUE, { durable: true });
await channel.prefetch(1);
await channel.consume(QUEUE, async (message) => {
  const { name } = JSON.parse(message.content.toString());
  await items.insertOne({ name, processedBy: "worker" });
  channel.ack(message);
});
console.log("waiting for jobs");

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.once(signal, async () => {
    await connection.close();
    await close();
    process.exit(0);
  });
}
