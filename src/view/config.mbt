// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Three-layer configuration (`Preset < Config < Flat`) for lease keep-alive and graceful drain.
#derive(Eq, Debug)
pub(all) struct HoldConfig {
  ttl_ms : Int32
  renew_ratio : Double
  jitter : Double
  drain_ms : Int32
  backoff_ms : Int32
}

///|
pub extend HoldConfig with Eq::{equal, not_equal}

///|
pub extend HoldConfig with Debug::{to_repr}

///|
pub let hold_preset : HoldConfig = {
  ttl_ms: @moonsd.ttl,
  renew_ratio: 1.0 / 3.0,
  jitter: 0.0,
  drain_ms: 0,
  backoff_ms: 200,
}

///|
pub fn HoldConfig::new(
  ttl_ms~ : Int32 = hold_preset.ttl_ms,
  renew_ratio~ : Double = hold_preset.renew_ratio,
  jitter~ : Double = hold_preset.jitter,
  drain_ms~ : Int32 = hold_preset.drain_ms,
  backoff_ms~ : Int32 = hold_preset.backoff_ms,
) -> HoldConfig {
  { ttl_ms, renew_ratio, jitter, drain_ms, backoff_ms, }
}

///|
/// Resolve `HoldConfig` with `@moonknob.Merge` precedence (`Preset < config < flat params`).
#callsite(autofill(loc))
pub fn HoldConfig::resolve(
  config? : HoldConfig,
  ttl_ms? : Int32,
  renew_ratio? : Double,
  jitter? : Double,
  drain_ms? : Int32,
  backoff_ms? : Int32,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[HoldConfig],
  loc~ : SourceLoc,
) -> HoldConfig raise @moonsd.Refused {
  let merge = @moonknob.Merge::new(wins.unwrap_or(@moonknob.Wins::Extra))
  let base = config.unwrap_or(hold_preset)
  let merged : HoldConfig = {
    ttl_ms: merge.pick("ttl_ms", base.ttl_ms, ttl_ms),
    renew_ratio: merge.pick("renew_ratio", base.renew_ratio, renew_ratio),
    jitter: merge.pick("jitter", base.jitter, jitter),
    drain_ms: merge.pick("drain_ms", base.drain_ms, drain_ms),
    backoff_ms: merge.pick("backoff_ms", base.backoff_ms, backoff_ms),
  }
  let policy = clash.unwrap_or(@moonknob.OnClash::Ignore)
  let out = merge.settle(policy, base, merged, "HoldConfig", loc~)
  out.validate()
  out
}

///|
pub fn HoldConfig::validate(self : HoldConfig) -> Unit raise @moonsd.Refused {
  if self.ttl_ms < 1 {
    raise @moonsd.Refused::Malformed("ttl_ms must be >= 1")
  }
  if self.renew_ratio <= 0.0 || self.renew_ratio >= 1.0 {
    raise @moonsd.Refused::Malformed("renew_ratio must be in (0.0, 1.0)")
  }
  if self.jitter < 0.0 || self.jitter >= 1.0 {
    raise @moonsd.Refused::Malformed("jitter must be in [0.0, 1.0)")
  }
  if self.drain_ms < 0 {
    raise @moonsd.Refused::Malformed("drain_ms must be >= 0")
  }
  if self.backoff_ms < 0 {
    raise @moonsd.Refused::Malformed("backoff_ms must be >= 0")
  }
}

///|
/// Three-layer configuration (`Preset < Config < Flat`) for `View` subscription governance.
#derive(Eq, Debug)
pub(all) struct ViewConfig {
  retry_ms : Int32
  panic_threshold : Double
  only_passing : Bool
}

///|
pub extend ViewConfig with Eq::{equal, not_equal}

///|
pub extend ViewConfig with Debug::{to_repr}

///|
pub let view_preset : ViewConfig = {
  retry_ms: @moonsd.retry,
  panic_threshold: 0.5,
  only_passing: false,
}

///|
pub fn ViewConfig::new(
  retry_ms~ : Int32 = view_preset.retry_ms,
  panic_threshold~ : Double = view_preset.panic_threshold,
  only_passing~ : Bool = view_preset.only_passing,
) -> ViewConfig {
  { retry_ms, panic_threshold, only_passing, }
}

///|
/// Resolve `ViewConfig` with `@moonknob.Merge` precedence (`Preset < config < flat params`).
#callsite(autofill(loc))
pub fn ViewConfig::resolve(
  config? : ViewConfig,
  retry_ms? : Int32,
  panic_threshold? : Double,
  only_passing? : Bool,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[ViewConfig],
  loc~ : SourceLoc,
) -> ViewConfig raise @moonsd.Refused {
  let merge = @moonknob.Merge::new(wins.unwrap_or(@moonknob.Wins::Extra))
  let base = config.unwrap_or(view_preset)
  let merged : ViewConfig = {
    retry_ms: merge.pick("retry_ms", base.retry_ms, retry_ms),
    panic_threshold: merge.pick(
      "panic_threshold",
      base.panic_threshold,
      panic_threshold,
    ),
    only_passing: merge.pick("only_passing", base.only_passing, only_passing),
  }
  let policy = clash.unwrap_or(@moonknob.OnClash::Ignore)
  let out = merge.settle(policy, base, merged, "ViewConfig", loc~)
  out.validate()
  out
}

///|
pub fn ViewConfig::validate(self : ViewConfig) -> Unit raise @moonsd.Refused {
  if self.retry_ms < 1 {
    raise @moonsd.Refused::Malformed("retry_ms must be >= 1")
  }
  if self.panic_threshold < 0.0 || self.panic_threshold > 1.0 {
    raise @moonsd.Refused::Malformed("panic_threshold must be in [0.0, 1.0]")
  }
}

///|
/// Three-layer configuration (`Preset < Config < Flat`) for deterministic subsetting.
#derive(Eq, Debug)
pub(all) struct SubsetConfig {
  client_index : Int32
  client_total : Int32
  subset_size : Int32
}

///|
pub extend SubsetConfig with Eq::{equal, not_equal}

///|
pub extend SubsetConfig with Debug::{to_repr}

///|
pub let subset_preset : SubsetConfig = {
  client_index: 0,
  client_total: 1,
  subset_size: 16,
}

///|
pub fn SubsetConfig::new(
  client_index~ : Int32 = subset_preset.client_index,
  client_total~ : Int32 = subset_preset.client_total,
  subset_size~ : Int32 = subset_preset.subset_size,
) -> SubsetConfig {
  { client_index, client_total, subset_size, }
}

///|
/// Resolve `SubsetConfig` with `@moonknob.Merge` precedence (`Preset < config < flat params`).
#callsite(autofill(loc))
pub fn SubsetConfig::resolve(
  config? : SubsetConfig,
  client_index? : Int32,
  client_total? : Int32,
  subset_size? : Int32,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[SubsetConfig],
  loc~ : SourceLoc,
) -> SubsetConfig raise @moonsd.Refused {
  let merge = @moonknob.Merge::new(wins.unwrap_or(@moonknob.Wins::Extra))
  let base = config.unwrap_or(subset_preset)
  let merged : SubsetConfig = {
    client_index: merge.pick("client_index", base.client_index, client_index),
    client_total: merge.pick("client_total", base.client_total, client_total),
    subset_size: merge.pick("subset_size", base.subset_size, subset_size),
  }
  let policy = clash.unwrap_or(@moonknob.OnClash::Ignore)
  let out = merge.settle(policy, base, merged, "SubsetConfig", loc~)
  out.validate()
  out
}

///|
pub fn SubsetConfig::validate(
  self : SubsetConfig,
) -> Unit raise @moonsd.Refused {
  if self.client_total < 1 {
    raise @moonsd.Refused::Malformed("client_total must be >= 1")
  }
  if self.client_index < 0 || self.client_index >= self.client_total {
    raise @moonsd.Refused::Malformed(
      "client_index must be in [0, client_total)",
    )
  }
  if self.subset_size < 1 {
    raise @moonsd.Refused::Malformed("subset_size must be >= 1")
  }
}
