// Fluent transaction builder and comparison/operation helpers for `KV::build_txn`.

///|
/// Compare a key's value against `value`.
pub fn cmp_value(
  key : Bytes,
  result : CompareResult,
  value : Bytes,
  range_end~ : Bytes = b"",
) -> Compare {
  {
    result,
    target: @moonetcd.CompareTarget::Value,
    key,
    range_end,
    target_union: @moonetcd.CmpTarget::Value(value),
  }
}

///|
/// Compare a key's version against `version`.
pub fn cmp_version(
  key : Bytes,
  result : CompareResult,
  version : Int64,
  range_end~ : Bytes = b"",
) -> Compare {
  {
    result,
    target: @moonetcd.CompareTarget::Version,
    key,
    range_end,
    target_union: @moonetcd.CmpTarget::Version(version),
  }
}

///|
/// Compare a key's modification revision against `rev`.
pub fn cmp_mod(
  key : Bytes,
  result : CompareResult,
  rev : Int64,
  range_end~ : Bytes = b"",
) -> Compare {
  {
    result,
    target: @moonetcd.CompareTarget::Mod,
    key,
    range_end,
    target_union: @moonetcd.CmpTarget::ModRevision(rev),
  }
}

///|
/// Compare a key's creation revision against `rev`.
pub fn cmp_create(
  key : Bytes,
  result : CompareResult,
  rev : Int64,
  range_end~ : Bytes = b"",
) -> Compare {
  {
    result,
    target: @moonetcd.CompareTarget::Create,
    key,
    range_end,
    target_union: @moonetcd.CmpTarget::CreateRevision(rev),
  }
}

///|
/// Compare a key's attached lease id against `lease`.
pub fn cmp_lease(
  key : Bytes,
  result : CompareResult,
  lease : Int64,
  range_end~ : Bytes = b"",
) -> Compare {
  {
    result,
    target: @moonetcd.CompareTarget::Lease,
    key,
    range_end,
    target_union: @moonetcd.CmpTarget::Lease(lease),
  }
}

///|
/// Build a `Put` transaction operation.
pub fn op_put(
  key : Bytes,
  value : Bytes,
  lease~ : Int64 = 0L,
  prev_kv~ : Bool = false,
) -> RequestOp {
  @moonetcd.RequestOp::RequestPut(@moonetcd.PutRequest::{
    key,
    value,
    lease,
    prev_kv,
    ignore_value: false,
    ignore_lease: false,
  })
}

///|
/// Build a single-key `Range` transaction operation.
pub fn op_get(key : Bytes) -> RequestOp {
  @moonetcd.RequestOp::RequestRange(@moonetcd.RangeRequest::{
    ..@moonetcd.RangeRequest::empty(),
    key,
  })
}

///|
/// Build a prefix `Range` transaction operation.
pub fn op_get_prefix(prefix : Bytes) -> RequestOp {
  let (key, range_end) = @moonetcd.prefix_range(prefix)
  @moonetcd.RequestOp::RequestRange(@moonetcd.RangeRequest::{
    ..@moonetcd.RangeRequest::empty(),
    key,
    range_end,
  })
}

///|
/// Build a `DeleteRange` transaction operation.
pub fn op_delete(
  key : Bytes,
  range_end~ : Bytes = b"",
  prev_kv~ : Bool = false,
) -> RequestOp {
  @moonetcd.RequestOp::RequestDeleteRange(@moonetcd.DeleteRangeRequest::{
    key,
    range_end,
    prev_kv,
  })
}

///|
/// Build a nested `Txn` transaction operation.
pub fn op_txn(txn : TxnRequest) -> RequestOp {
  @moonetcd.RequestOp::RequestTxn(txn)
}

///|
/// Fluent builder for atomic `If` / `Then` / `Else` etcd transactions.
pub struct TxnBuilder {
  kv : KV
  compares : Array[Compare]
  success : Array[RequestOp]
  failure : Array[RequestOp]
}

///|
/// Start building a transaction on this `KV` handle.
pub fn KV::build_txn(self : KV) -> TxnBuilder {
  { kv: self, compares: [], success: [], failure: [], }
}

///|
/// Add a comparison predicate (`If`).
pub fn TxnBuilder::when(self : TxnBuilder, cmp : Compare) -> TxnBuilder {
  self.compares.push(cmp)
  self
}

///|
/// Add an operation to the success branch (`Then`).
pub fn TxnBuilder::then_op(self : TxnBuilder, op : RequestOp) -> TxnBuilder {
  self.success.push(op)
  self
}

///|
/// Add a `Put` to the success branch.
pub fn TxnBuilder::then_put(
  self : TxnBuilder,
  key : Bytes,
  value : Bytes,
  lease~ : Int64 = 0L,
  prev_kv~ : Bool = false,
) -> TxnBuilder {
  self.then_op(op_put(key, value, lease~, prev_kv~))
}

///|
/// Add a single-key `Get` to the success branch.
pub fn TxnBuilder::then_get(self : TxnBuilder, key : Bytes) -> TxnBuilder {
  self.then_op(op_get(key))
}

///|
/// Add a `Delete` to the success branch.
pub fn TxnBuilder::then_delete(
  self : TxnBuilder,
  key : Bytes,
  range_end~ : Bytes = b"",
  prev_kv~ : Bool = false,
) -> TxnBuilder {
  self.then_op(op_delete(key, range_end~, prev_kv~))
}

///|
/// Add an operation to the failure branch (`Else`).
pub fn TxnBuilder::else_op(self : TxnBuilder, op : RequestOp) -> TxnBuilder {
  self.failure.push(op)
  self
}

///|
/// Add a `Put` to the failure branch.
pub fn TxnBuilder::else_put(
  self : TxnBuilder,
  key : Bytes,
  value : Bytes,
  lease~ : Int64 = 0L,
  prev_kv~ : Bool = false,
) -> TxnBuilder {
  self.else_op(op_put(key, value, lease~, prev_kv~))
}

///|
/// Add a single-key `Get` to the failure branch.
pub fn TxnBuilder::else_get(self : TxnBuilder, key : Bytes) -> TxnBuilder {
  self.else_op(op_get(key))
}

///|
/// Add a `Delete` to the failure branch.
pub fn TxnBuilder::else_delete(
  self : TxnBuilder,
  key : Bytes,
  range_end~ : Bytes = b"",
  prev_kv~ : Bool = false,
) -> TxnBuilder {
  self.else_op(op_delete(key, range_end~, prev_kv~))
}

///|
/// Materialize the accumulated `TxnRequest`.
pub fn TxnBuilder::build(self : TxnBuilder) -> TxnRequest {
  { compare: self.compares, success: self.success, failure: self.failure, }
}

///|
/// Execute the built transaction against etcd.
pub async fn TxnBuilder::commit(
  self : TxnBuilder,
) -> TxnResponse raise EtcdError {
  self.kv.txn(self.build())
}
