name = "moonbitstack/moonredis"

version = "0.4.3"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonsd"

license = "Apache-2.0"

keywords = [
  "redis",
  "client",
  "resp",
  "resp2",
  "resp3",
  "pipeline",
  "transaction",
  "pubsub",
  "pub-sub",
  "cluster",
  "redis-cluster",
  "sentinel",
  "cache",
  "key-value",
  "service-discovery",
  "json",
  "jsonpath",
  "redisjson",
  "redisearch",
  "full-text-search",
  "vector-search",
  "knn",
  "timeseries",
  "bloom-filter",
  "cuckoo-filter",
  "count-min-sketch",
  "top-k",
  "t-digest",
  "redis-py",
  "go-redis",
  "valkey",
]

description = "A Redis client for MoonBit: RESP2 and RESP3, pipelines, transactions, pub/sub, cluster and sentinel."

source = "src"

import {
  "moonbitstack/moonjson@0.7.0",
  "moonbitstack/moonsd@0.3.3",
  "moonbitstack/moonnet@0.6.1",
  "moonbitstack/moontls@0.12.1",
  "moonbitstack/moonward@0.4.2",
  "moonbitlang/async@0.22.11",
  "moonbitstack/moonpool@0.6.2",
}
