// t-Digest streaming quantile commands.

///|
/// `TDIGEST.CREATE key [COMPRESSION compression]`: create a t-digest. A higher compression
/// keeps more centroids and estimates the tails more precisely.
pub async fn Client::tdigest_create(
  self : Client,
  key : String,
  compression? : Int64,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.CREATE", arg_string(key)]
  push_some(args, b"COMPRESSION", compression.map(arg_int64))
  status_ok(self.command(args))
}

///|
/// `TDIGEST.RESET key`: empty a t-digest without dropping the key.
pub async fn Client::tdigest_reset(
  self : Client,
  key : String,
) -> Unit raise RedisError {
  status_ok(self.command([b"TDIGEST.RESET", arg_string(key)]))
}

///|
/// `TDIGEST.ADD key value [value ...]`: add observations.
pub async fn Client::tdigest_add(
  self : Client,
  key : String,
  values : Array[Double],
) -> Unit raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.ADD", arg_string(key)]
  for value in values {
    args.push(arg_double(value))
  }
  status_ok(self.command(args))
}

///|
/// `TDIGEST.MERGE destination numKeys source... [COMPRESSION c] [OVERRIDE]`: merge
/// sketches into one; `overwrite` replaces the destination's contents instead of adding.
pub async fn Client::tdigest_merge(
  self : Client,
  destination : String,
  sources : Array[String],
  compression? : Int64,
  overwrite? : Bool,
) -> Unit raise RedisError {
  let args : Array[Bytes] = [
    b"TDIGEST.MERGE",
    arg_string(destination),
    arg_int(sources.length()),
  ]
  for source in sources {
    args.push(arg_string(source))
  }
  push_some(args, b"COMPRESSION", compression.map(arg_int64))
  if overwrite.unwrap_or(false) {
    args.push(b"OVERRIDE")
  }
  status_ok(self.command(args))
}

///|
/// `TDIGEST.MIN key`: the smallest observation, or `NaN` when the sketch is empty.
pub async fn Client::tdigest_min(
  self : Client,
  key : String,
) -> Double raise RedisError {
  numeric_value(self.command([b"TDIGEST.MIN", arg_string(key)]))
}

///|
/// `TDIGEST.MAX key`: the largest observation, or `NaN` when the sketch is empty.
pub async fn Client::tdigest_max(
  self : Client,
  key : String,
) -> Double raise RedisError {
  numeric_value(self.command([b"TDIGEST.MAX", arg_string(key)]))
}

///|
/// `TDIGEST.QUANTILE key quantile [quantile ...]`: the value at each quantile, 0 to 1.
pub async fn Client::tdigest_quantile(
  self : Client,
  key : String,
  quantiles : Array[Double],
) -> Array[Double] raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.QUANTILE", arg_string(key)]
  for quantile in quantiles {
    args.push(arg_double(quantile))
  }
  expect_array(self.command(args)).map(numeric_value)
}

///|
/// `TDIGEST.CDF key value [value ...]`: the fraction of observations at or below each
/// value.
pub async fn Client::tdigest_cdf(
  self : Client,
  key : String,
  values : Array[Double],
) -> Array[Double] raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.CDF", arg_string(key)]
  for value in values {
    args.push(arg_double(value))
  }
  expect_array(self.command(args)).map(numeric_value)
}

///|
/// `TDIGEST.RANK key value [value ...]`: how many observations are below each value.
pub async fn Client::tdigest_rank(
  self : Client,
  key : String,
  values : Array[Double],
) -> Array[Int64] raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.RANK", arg_string(key)]
  for value in values {
    args.push(arg_double(value))
  }
  expect_array(self.command(args)).map(expect_int64)
}

///|
/// `TDIGEST.REVRANK key value [value ...]`: how many observations are above each value.
pub async fn Client::tdigest_revrank(
  self : Client,
  key : String,
  values : Array[Double],
) -> Array[Int64] raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.REVRANK", arg_string(key)]
  for value in values {
    args.push(arg_double(value))
  }
  expect_array(self.command(args)).map(expect_int64)
}

///|
/// `TDIGEST.BYRANK key rank [rank ...]`: the value at each rank.
pub async fn Client::tdigest_byrank(
  self : Client,
  key : String,
  ranks : Array[Int64],
) -> Array[Double] raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.BYRANK", arg_string(key)]
  for rank in ranks {
    args.push(arg_int64(rank))
  }
  expect_array(self.command(args)).map(numeric_value)
}

///|
/// `TDIGEST.BYREVRANK key rank [rank ...]`: the value at each reverse rank.
pub async fn Client::tdigest_byrevrank(
  self : Client,
  key : String,
  ranks : Array[Int64],
) -> Array[Double] raise RedisError {
  let args : Array[Bytes] = [b"TDIGEST.BYREVRANK", arg_string(key)]
  for rank in ranks {
    args.push(arg_int64(rank))
  }
  expect_array(self.command(args)).map(numeric_value)
}

///|
/// `TDIGEST.TRIMMED_MEAN key low_cut high_cut`: the mean after dropping the observations
/// below `low_cut` and above `high_cut`, both quantiles from 0 to 1.
pub async fn Client::tdigest_trimmed_mean(
  self : Client,
  key : String,
  low_cut : Double,
  high_cut : Double,
) -> Double raise RedisError {
  numeric_value(
    self.command([
      b"TDIGEST.TRIMMED_MEAN",
      arg_string(key),
      arg_double(low_cut),
      arg_double(high_cut),
    ]),
  )
}

///|
/// `TDIGEST.INFO key`: compression, capacity, and how many observations were merged.
pub async fn Client::tdigest_info(
  self : Client,
  key : String,
) -> Info raise RedisError {
  decode_info(self.command([b"TDIGEST.INFO", arg_string(key)]))
}
