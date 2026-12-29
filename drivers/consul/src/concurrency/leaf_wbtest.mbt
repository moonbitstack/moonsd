// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "LockOptions::resolve and SemaphoreOptions::resolve merge layers" {
  let l = LockOptions::resolve(wait=30_000_000_000L, retry=250)
  assert_eq(l.wait, 30_000_000_000L)
  assert_eq(l.retry, 250)
  let s = SemaphoreOptions::resolve(monitor_retries=3, monitor_retry=500)
  assert_eq(s.monitor_retries, 3)
  assert_eq(s.monitor_retry, 500)
}
