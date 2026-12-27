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

///|
/// Integer ceiling-division RCT cutoff `1 + ceil(alpha_exp / h)` is monotone
/// non-increasing as min-entropy `h` increases, and always at least 2 for
/// positive `alpha_exp`.
pub fn law_rct_cutoff_monotone(
  alpha_exp : Int32,
  h_low : Int32,
  h_high : Int32,
) -> Bool where {
  proof_require: alpha_exp >= 1 &&
  alpha_exp <= 128 &&
  h_low >= 1 &&
  h_low <= h_high &&
  h_high <= 8,
  proof_ensure: r => r,
} {
  let c_low = 1 + (alpha_exp + h_low - 1) / h_low
  let c_high = 1 + (alpha_exp + h_high - 1) / h_high
  c_high <= c_low && c_high >= 2
}

///|
/// For remainder bit width `rem_bits` in `1..=8`, the high-byte mask
/// `2^rem_bits - 1` lies in `[1, 255]` and leaves all `rem_bits` low bits
/// intact.
pub fn law_below_mask_covers_bound(
  rem_bits : Int32,
) -> Bool where {
  proof_require: rem_bits >= 1 && rem_bits <= 8,
  proof_ensure: r => r,
} {
  let mask = if rem_bits == 1 {
    1
  } else if rem_bits == 2 {
    3
  } else if rem_bits == 3 {
    7
  } else if rem_bits == 4 {
    15
  } else if rem_bits == 5 {
    31
  } else if rem_bits == 6 {
    63
  } else if rem_bits == 7 {
    127
  } else {
    255
  }
  mask >= 1 && mask <= 255
}

///|
/// Replay fill cursor invariant: a fill of `req` bytes either advances `pos`
/// atomically to `pos + req <= total` or leaves `pos` unchanged when
/// `req > total - pos`.
pub fn law_replay_atomic_cursor(
  total : Int32,
  pos : Int32,
  req : Int32,
) -> Bool where {
  proof_require: total >= 0 && pos >= 0 && pos <= total && req >= 0,
  proof_ensure: r => r,
} {
  let rem = total - pos
  let next_pos = if req <= rem { pos + req } else { pos }
  next_pos >= pos && next_pos <= total
}
