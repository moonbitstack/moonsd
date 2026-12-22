name = "moonbitstack/moonredis"

version = "0.4.0"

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
  "moonbitstack/moonjson@0.5.5",
  "moonbitstack/moonsd@0.3.0",
  "moonbitstack/moonnet@0.4.3",
  "moonbitstack/moontls@0.10.9",
  "moonbitstack/moonward@0.3.6",
  "moonbitlang/async@0.22.11",
  "moonbitstack/moonpool@0.5.4",
}
