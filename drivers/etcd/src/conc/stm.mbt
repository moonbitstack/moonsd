// Stm: optimistic software transactional memory over etcd MVCC `Txn`.
// Tracks a read set (`ModRevision` / `CreateRevision == 0`) and write set, then
// commits atomically with retry on conflict.

///|
/// Isolation level for `apply_stm`.
pub(all) enum Isolation {
  SerializableSnapshot
  RepeatableReads
  ReadCommitted
}

///|
/// Read/write transaction handle passed into an `apply_stm` closure.
pub struct Stm {
  kv : @client.KV
  isolation : Isolation
  mut first_rev : Int64
  reads : Map[Bytes, @moonetcd.KeyValue?]
  writes : Array[(Bytes, Bytes?)]
}

///|
fn Stm::find_write(self : Stm, key : Bytes) -> Bytes?? {
  let mut i = self.writes.length() - 1
  while i >= 0 {
    if self.writes[i].0 == key {
      return Some(self.writes[i].1)
    }
    i = i - 1
  }
  None
}

///|
/// Read `key` within the transaction, recording it in the read set.
pub async fn Stm::get(
  self : Stm,
  key : Bytes,
) -> Bytes? raise @client.EtcdError {
  if self.find_write(key) is Some(entry) {
    return entry
  }
  match self.reads.get(key) {
    Some(cached) =>
      match cached {
        Some(kv) => Some(kv.value)
        None => None
      }
    None => {
      let req = match self.isolation {
        SerializableSnapshot =>
          @moonetcd.RangeRequest::{
            ..@moonetcd.RangeRequest::empty(),
            key,
            revision: self.first_rev,
          }
        RepeatableReads | ReadCommitted =>
          @moonetcd.RangeRequest::{ ..@moonetcd.RangeRequest::empty(), key, }
      }
      let resp = self.kv.range(req)
      if self.first_rev == 0L {
        self.first_rev = resp.header.revision
      }
      let found = if resp.kvs.length() > 0 { Some(resp.kvs[0]) } else { None }
      self.reads.set(key, found)
      match found {
        Some(kv) => Some(kv.value)
        None => None
      }
    }
  }
}

///|
/// Stage a `Put` for `key = value` in the transaction write set.
pub fn Stm::put(self : Stm, key : Bytes, value : Bytes) -> Unit {
  self.writes.push((key, Some(value)))
}

///|
/// Stage a `Delete` for `key` in the transaction write set.
pub fn Stm::del(self : Stm, key : Bytes) -> Unit {
  self.writes.push((key, None))
}

///|
/// Return the modification revision observed for `key`, or `0` if absent.
pub async fn Stm::rev(self : Stm, key : Bytes) -> Int64 raise @client.EtcdError {
  ignore(self.get(key))
  match self.reads.get(key) {
    Some(Some(kv)) => kv.mod_revision
    _ => 0L
  }
}

///|
fn Stm::build_txn(self : Stm) -> @moonetcd.TxnRequest {
  let builder = self.kv.build_txn()
  match self.isolation {
    ReadCommitted => ()
    SerializableSnapshot | RepeatableReads =>
      self.reads.each((key, found) => {
        match found {
          Some(kv) =>
            ignore(
              builder.when(
                @client.cmp_mod(
                  key,
                  @moonetcd.CompareResult::Equal,
                  kv.mod_revision,
                ),
              ),
            )
          None =>
            ignore(
              builder.when(
                @client.cmp_create(key, @moonetcd.CompareResult::Equal, 0L),
              ),
            )
        }
      })
  }
  // Deduplicate writes, keeping the latest staged operation per key.
  let emitted : Map[Bytes, Bool] = Map([])
  let mut i = self.writes.length() - 1
  while i >= 0 {
    let entry = self.writes[i]
    if emitted.get(entry.0) is None {
      emitted.set(entry.0, true)
      match entry.1 {
        Some(v) => ignore(builder.then_put(entry.0, v))
        None => ignore(builder.then_delete(entry.0))
      }
    }
    i = i - 1
  }
  builder.build()
}

///|
/// Execute `body` in an optimistic etcd transaction, retrying on conflict up to
/// `max_retries` times with linear backoff.
pub async fn[T] apply_stm(
  client : @client.Client,
  body : async (Stm) -> T,
  isolation~ : Isolation = SerializableSnapshot,
  max_retries~ : Int32 = 32,
) -> (T, @moonetcd.TxnResponse) {
  let kv = client.kv()
  let mut attempt = 0
  for ;; {
    let stm = Stm::{ kv, isolation, first_rev: 0L, reads: Map([]), writes: [], }
    let result = body(stm)
    let txn_resp = kv.txn(stm.build_txn())
    if txn_resp.succeeded {
      return (result, txn_resp)
    }
    attempt = attempt + 1
    if attempt >= max_retries {
      raise @moonetcd.EtcdError::Refused(@moonetcd.Status::{
        code: 10,
        message: "stm: transaction aborted after max retries",
      })
    }
    @async.sleep(if attempt < 10 { attempt * 2 } else { 20 })
  }
}
