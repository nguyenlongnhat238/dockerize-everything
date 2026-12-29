import amqp from "amqplib";
import { required } from "./config.js";

export const QUEUE = "jobs";

export const connect = () =>
  amqp.connect({
    hostname: required("RABBITMQ_HOST"),
    username: required("RABBITMQ_USER"),
    password: required("RABBITMQ_PASSWORD"),
  });
