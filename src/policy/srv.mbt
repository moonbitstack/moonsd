// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// RFC 2782 DNS SRV record value (pure Sans-I/O representation).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SrvRecord {
  priority : Int32
  weight : Int32
  port : Int32
  target : String
}

///|
pub extend SrvRecord with Eq::{equal, not_equal}

///|
pub extend SrvRecord with Debug::{to_repr}

///|
pub extend SrvRecord with ToJson::{to_json}

///|
pub extend SrvRecord with @json.FromJson::{from_json}

///|
pub fn SrvRecord::new(
  target : String,
  port : Int32,
  priority~ : Int32 = 0,
  weight~ : Int32 = 1,
) -> SrvRecord {
  { priority, weight, port, target, }
}

///|
/// Parse RFC 6763 DNS-SD TXT strings (`key=value` or bare flag `key`) into a metadata map.
pub fn parse_txt(entries : ArrayView[String]) -> Map[String, String] {
  let meta : Map[String, String] = Map([])
  for entry in entries {
    let trimmed = entry.trim()
    if trimmed == "" {
      continue
    }
    match trimmed.find("=") {
      Some(eq) => {
        let key = trimmed[:eq].trim().to_owned()
        let value = trimmed[eq + 1:].to_owned()
        if key != "" {
          meta[key] = value
        }
      }
      None => meta[trimmed.to_owned()] = "true"
    }
  }
  meta
}

///|
fn strip_trailing_dot(host : String) -> String {
  if host.has_suffix(".") && host.length() > 1 {
    host[:host.length() - 1].to_owned()
  } else {
    host
  }
}

///|
/// Project RFC 2782 DNS `SRV` records and optional RFC 6763 `TXT` metadata strings into endpoints.
///
/// Only the lowest numerical `priority` group (highest preference per RFC 2782) is selected.
/// Records targeting `.` (RFC 2782 "service decidedly not available") are ignored.
/// Endpoints carry `srv_priority` in metadata for callers that inspect it.
pub fn endpoints_of_srv(
  records : ArrayView[SrvRecord],
  txt_meta? : ArrayView[String],
) -> Array[@moonsd.Endpoint] {
  let usable : Array[SrvRecord] = []
  for rec in records {
    if rec.target != "." &&
      rec.target != "" &&
      rec.port >= 0 &&
      rec.port <= 65535 {
      usable.push(rec)
    }
  }
  if usable.is_empty() {
    return []
  }
  let mut best_priority = usable[0].priority
  for rec in usable {
    if rec.priority < best_priority {
      best_priority = rec.priority
    }
  }
  let base_meta = match txt_meta {
    Some(entries) => parse_txt(entries)
    None => Map([])
  }
  let out : Array[@moonsd.Endpoint] = []
  for rec in usable {
    if rec.priority == best_priority {
      let host = strip_trailing_dot(rec.target)
      let meta = base_meta.copy()
      meta["srv_priority"] = rec.priority.to_string()
      let w = if rec.weight < 0 { 0 } else { rec.weight }
      out.push(@moonsd.Endpoint::new(host, rec.port, weight=w, metadata=meta))
    }
  }
  sort_unique(out)
}
