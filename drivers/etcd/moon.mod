name = "moonbitstack/moonetcd"

version = "0.4.0"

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
  "moonbitstack/moonjson@0.8.0",
  "moonbitstack/moonknob@0.5.0",
  "moonbitstack/moonward@0.5.0",
  "moonbitstack/moonsd@0.4.0",
  "moonbitstack/moonrpc@0.26.2",
  "moonbitstack/moonproto@0.5.0",
  "moonbitstack/moonhttp@0.20.0",
  "moonbitstack/moonnet@0.7.0",
  "moonbitstack/moonbase@0.9.0",
  "moonbitstack/mooncred@0.12.0",
  "moonbitstack/moontls@0.13.0",
  "moonbitlang/async@0.22.11",
}

source = "src"
