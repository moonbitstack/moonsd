// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Watches a Connect service leaf certificate using blocking queries and
/// delivers updated certificates whenever the CA rotates roots or re-issues
/// the leaf.
pub struct LeafCertWatcher {
  client : @moonconsul.Client
  service : String
  retry : Int32
  limit : Int32
}

///|
pub fn LeafCertWatcher::new(
  client : @moonconsul.Client,
  service : String,
  retry~ : Int32 = 5000,
  limit~ : Int32 = 180_000,
) -> LeafCertWatcher {
  { client, service, retry, limit, }
}

///|
/// Watch the leaf certificate until the task is cancelled, calling `handler`
/// with each new serial number / certificate.
pub async fn LeafCertWatcher::watch(
  self : LeafCertWatcher,
  handler : async (@moonconsul.LeafCert) -> Unit,
  options~ : @moonconsul.QueryOptions = @moonconsul.default_query_options,
) -> Unit {
  let mut index = 0UL
  let mut last_serial : String? = None
  let mut failures = 0
  for ;; {
    let (cert, meta) = self.client
      .agent()
      .connect_leaf(self.service, options={
        ..options,
        wait_index: Some(index),
      }) catch {
        e if @async.is_being_cancelled() => raise e
        _ => {
          failures += 1
          @async.sleep(backoff(failures, self.retry, self.limit))
          continue
        }
      }
    failures = 0
    index = next_index(index, meta.last_index)
    if last_serial != Some(cert.serial_number) {
      last_serial = Some(cert.serial_number)
      handler(cert)
    }
  }
}
