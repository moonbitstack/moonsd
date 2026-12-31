name = "moonbitstack/moonsd"

version = "0.4.1"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonsd"

license = "Apache-2.0"

keywords = [
  "service-discovery",
  "discovery",
  "registry",
  "service-registry",
  "register",
  "lease",
  "watcher",
  "endpoint",
  "microservices",
  "backend",
  "redis",
  "etcd",
  "consul",
  "conformance",
  "json",
  "snapshot",
  "restore",
  "revision",
  "in-memory",
  "async",
  "kratos",
  "go-zero",
  "service-mesh",
  "locality",
  "subsetting",
  "dns-sd",
  "srv",
  "health-check",
  "envoy",
]

description = "Service discovery for MoonBit: the contract a registry implements, an in-process registry, a conformance suite, and clients for Redis, etcd and Consul."

import {
  "moonbitlang/async@0.22.11",
  "moonbitstack/moonjson@0.8.1",
  "moonbitstack/moonknob@0.5.1",
  "moonbitstack/moonward@0.5.1",
}

source = "src"
