name = "moonbitstack/moonetcd"

version = "0.4.1"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonsd"

license = "Apache-2.0"

keywords = [
  "etcd",
  "etcdv3",
  "client",
  "grpc",
  "grpc-gateway",
  "gateway",
  "http",
  "json",
  "rest",
  "kv",
  "key-value",
  "watch",
  "lease",
  "lock",
  "distributed-lock",
  "rwlock",
  "stm",
  "election",
  "leader-election",
  "transaction",
  "service-discovery",
  "tls",
  "ssl",
  "https",
  "mtls",
  "mutual-tls",
  "certificate",
  "x509",
  "ca",
  "alpn",
  "sni",
  "server-name",
  "secure",
  "clientv3",
  "etcd-v3",
]

description = "An etcd v3 client for MoonBit."

import {
  "moonbitstack/moonjson@0.8.1",
  "moonbitstack/moonknob@0.5.1",
  "moonbitstack/moonward@0.5.1",
  "moonbitstack/moonsd@0.4.1",
  "moonbitstack/moonrpc@0.29.0",
  "moonbitstack/moonproto@0.5.1",
  "moonbitstack/moonhttp@0.20.1",
  "moonbitstack/moonnet@0.7.1",
  "moonbitstack/moonbase@0.9.0",
  "moonbitstack/mooncred@0.12.1",
  "moonbitstack/moontls@0.13.1",
  "moonbitlang/async@0.22.11",
}

source = "src"
