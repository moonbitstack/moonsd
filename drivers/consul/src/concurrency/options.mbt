// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Merge `default_lock_options < options < flat` according to `wins`.
#callsite(autofill(loc))
pub fn LockOptions::resolve(
  options? : LockOptions,
  value? : Bytes,
  session? : String?,
  entry? : @moonconsul.SessionEntry,
  wait? : Int64,
  retry? : Int32,
  monitor_retries? : Int32,
  monitor_retry? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[LockOptions] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> LockOptions {
  let base = options.unwrap_or(default_lock_options)
  let m = @moonknob.Merge::new(wins)
  let pick_entry = match entry {
    Some(e) =>
      match wins {
        @moonknob.Wins::Extra => e
        @moonknob.Wins::Base => base.entry
      }
    None => base.entry
  }
  let merged : LockOptions = {
    value: m.pick("value", base.value, value),
    session: m.pick("session", base.session, session),
    entry: pick_entry,
    wait: m.pick("wait", base.wait, wait),
    retry: m.pick("retry", base.retry, retry),
    monitor_retries: m.pick(
      "monitor_retries",
      base.monitor_retries,
      monitor_retries,
    ),
    monitor_retry: m.pick("monitor_retry", base.monitor_retry, monitor_retry),
  }
  m.settle(clash, base, merged, "LockOptions::resolve", loc~)
}

///|
/// Merge `default_semaphore_options < options < flat` according to `wins`.
#callsite(autofill(loc))
pub fn SemaphoreOptions::resolve(
  options? : SemaphoreOptions,
  value? : Bytes,
  session? : String?,
  entry? : @moonconsul.SessionEntry,
  wait? : Int64,
  monitor_retries? : Int32,
  monitor_retry? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[SemaphoreOptions] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> SemaphoreOptions {
  let base = options.unwrap_or(default_semaphore_options)
  let m = @moonknob.Merge::new(wins)
  let pick_entry = match entry {
    Some(e) =>
      match wins {
        @moonknob.Wins::Extra => e
        @moonknob.Wins::Base => base.entry
      }
    None => base.entry
  }
  let merged : SemaphoreOptions = {
    value: m.pick("value", base.value, value),
    session: m.pick("session", base.session, session),
    entry: pick_entry,
    wait: m.pick("wait", base.wait, wait),
    monitor_retries: m.pick(
      "monitor_retries",
      base.monitor_retries,
      monitor_retries,
    ),
    monitor_retry: m.pick("monitor_retry", base.monitor_retry, monitor_retry),
  }
  m.settle(clash, base, merged, "SemaphoreOptions::resolve", loc~)
}
