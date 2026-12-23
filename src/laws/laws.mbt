///|
/// Clamp an entropy byte count to the `[0, 65536]` law domain.
pub fn clamp_entropy_len(
  n : Int32,
) -> Int32 where {
  proof_ensure: r => valid_entropy_len(r),
} {
  if n < 0 {
    0
  } else if n > 65536 {
    65536
  } else {
    n
  }
}

///|
/// Compute the remaining entropy budget without underflowing zero.
pub fn remaining_entropy_budget(
  used : Int32,
  limit : Int32,
) -> Int32 where {
  proof_require: used >= 0 && limit >= 0 && used <= limit,
  proof_ensure: r => r >= 0 && used + r == limit,
} {
  limit - used
}

///|
/// Verify that a sampled integer lies strictly within `[0, bound)`.
pub fn valid_sample_bound(
  value : Int32,
  bound : Int32,
) -> Bool where {
  proof_require: bound >= 1 && value >= 0 && value < bound,
  proof_ensure: r => r,
} {
  value >= 0 && value < bound
}
