// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
pub using @moonsd {type View, type ViewDiff, diff_endpoints, should_panic}

///|
/// Build a `View` configured from a `ViewConfig` with optional diff and panic callbacks.
pub fn new_view(
  config~ : ViewConfig = view_preset,
  on_diff? : (ViewDiff) -> Unit,
  on_panic? : (Int32, Int32) -> Unit,
) -> View {
  @moonsd.View::new(panic_threshold=config.panic_threshold, on_diff?, on_panic?)
}

///|
/// Apply a health-aware update to `view` according to `config`.
pub fn apply_update(
  view : View,
  update : @moonsd.Update,
  config~ : ViewConfig = view_preset,
) -> Bool {
  let endpoints = if config.only_passing {
    @policy.filter_passing(update.endpoints)
  } else {
    @policy.filter_routable(update.endpoints)
  }
  view.apply({ endpoints, revision: update.revision, })
}

///|
/// Follow `service` applying `ViewConfig` health filtering and panic-threshold protection.
pub async fn follow_with(
  view : View,
  discovery : &@moonsd.Discovery,
  service : String,
  config~ : ViewConfig = view_preset,
  report? : (Error) -> Unit,
) -> Unit {
  let tell = report.unwrap_or(_ => ())
  for ;; {
    follow_once_cfg(view, discovery, service, config) catch {
      e if @async.is_being_cancelled() => raise e
      e => tell(e)
    }
    @async.sleep(config.retry_ms)
  }
}

///|
async fn follow_once_cfg(
  view : View,
  discovery : &@moonsd.Discovery,
  service : String,
  config : ViewConfig,
) -> Unit {
  let watcher = discovery.watch(service)
  defer watcher.close()
  for ;; {
    ignore(apply_update(view, watcher.next(), config~))
  }
}
