///|
/// Compute the NIST SP 800-90B §4.4.1 Repetition Count Test cutoff
/// `C = 1 + ceil(alpha_exp / min_entropy_bits)` for false-positive rate
/// `alpha = 2^(-alpha_exp)`.
pub fn rct_cutoff(min_entropy_bits~ : Double, alpha_exp~ : Int32 = 20) -> Int32 {
  if min_entropy_bits <= 0.0 || alpha_exp <= 0 {
    abort("moonseed.rct_cutoff: entropy and alpha exponent must be positive")
  }
  1 + (alpha_exp.to_double() / min_entropy_bits).ceil().to_int()
}

///|
/// Compute the NIST SP 800-90B §4.4.2 Adaptive Proportion Test cutoff for a
/// sliding window of `window` samples with per-sample min-entropy
/// `min_entropy_bits` and false-positive rate `alpha = 2^(-alpha_exp)`.
pub fn apt_cutoff(
  min_entropy_bits~ : Double,
  window~ : Int32 = 512,
  alpha_exp~ : Int32 = 20,
) -> Int32 {
  if min_entropy_bits <= 0.0 || window < 2 || alpha_exp <= 0 {
    abort("moonseed.apt_cutoff: invalid parameters")
  }
  let p = @math.pow(2.0, -min_entropy_bits)
  if p >= 1.0 {
    return window
  }
  let q = 1.0 - p
  let n = window - 1
  let alpha = @math.pow(2.0, -alpha_exp.to_double())
  let log_p = @math.ln(p)
  let log_q = @math.ln(q)
  let mut log_binom = 0.0
  let mut cdf = 0.0
  for k in 0..<=n {
    if k > 0 {
      log_binom += @math.ln((n - k + 1).to_double()) - @math.ln(k.to_double())
    }
    let pmf = @math.exp(
      log_binom + k.to_double() * log_p + (n - k).to_double() * log_q,
    )
    cdf += pmf
    // Smallest C = k + 2 such that P(Bin(n, p) >= k + 1) <= alpha.
    if 1.0 - cdf <= alpha {
      return k + 2
    }
  }
  window
}

///|
/// NIST SP 800-90B §4.4.1 Repetition Count Test (RCT).
///
/// Flags stuck-at faults when the same byte repeats `cutoff` consecutive times.
pub struct Rct {
  cutoff : Int32
  priv mut last : Byte
  priv mut count : Int32
  priv mut seen : Bool
}

///|
/// Create a Repetition Count Test with cutoff derived from `min_entropy_bits`.
pub fn Rct::new(min_entropy_bits~ : Double, alpha_exp~ : Int32 = 20) -> Rct {
  {
    cutoff: rct_cutoff(min_entropy_bits~, alpha_exp~),
    last: b'\x00',
    count: 0,
    seen: false,
  }
}

///|
/// Feed one byte sample into the Repetition Count Test.
///
/// Raises `Unavailable::Failed("rct")` when `cutoff` identical bytes occur in a row.
pub fn Rct::feed(self : Rct, sample : Byte) -> Unit raise Unavailable {
  if !self.seen {
    self.last = sample
    self.count = 1
    self.seen = true
    return
  }
  if sample == self.last {
    self.count += 1
    if self.count >= self.cutoff {
      raise Failed("rct")
    }
  } else {
    self.last = sample
    self.count = 1
  }
}

///|
/// NIST SP 800-90B §4.4.2 Adaptive Proportion Test (APT).
///
/// Flags localized bias when the window's anchor byte appears at least `cutoff`
/// times within a window of `window` samples.
pub struct Apt {
  cutoff : Int32
  window : Int32
  priv mut anchor : Byte
  priv mut count : Int32
  priv mut pos : Int32
}

///|
/// Create an Adaptive Proportion Test with cutoff derived from
/// `min_entropy_bits` and `window`.
pub fn Apt::new(
  min_entropy_bits~ : Double,
  window~ : Int32 = 512,
  alpha_exp~ : Int32 = 20,
) -> Apt {
  {
    cutoff: apt_cutoff(min_entropy_bits~, window~, alpha_exp~),
    window,
    anchor: b'\x00',
    count: 0,
    pos: 0,
  }
}

///|
/// Feed one byte sample into the Adaptive Proportion Test.
///
/// Raises `Unavailable::Failed("apt")` when the anchor count reaches `cutoff`.
pub fn Apt::feed(self : Apt, sample : Byte) -> Unit raise Unavailable {
  if self.pos == 0 {
    self.anchor = sample
    self.count = 1
    self.pos = 1
    return
  }
  if sample == self.anchor {
    self.count += 1
    if self.count >= self.cutoff {
      raise Failed("apt")
    }
  }
  self.pos += 1
  if self.pos >= self.window {
    self.pos = 0
  }
}

///|
/// Decorator wrapping any `Source` with continuous NIST SP 800-90B RCT and APT
/// online health checks. Zeroes the output buffer before re-raising on failure.
pub struct HealthySource[S] {
  priv source : S
  rct : Rct
  apt : Apt
}

///|
/// Wrap `source` with online RCT and APT health tests.
pub fn[S] HealthySource::new(
  source : S,
  min_entropy_bits~ : Double = 1.0,
  alpha_exp~ : Int32 = 20,
  window~ : Int32 = 512,
) -> HealthySource[S] {
  {
    source,
    rct: Rct::new(min_entropy_bits~, alpha_exp~),
    apt: Apt::new(min_entropy_bits~, window~, alpha_exp~),
  }
}

///|
pub impl[S : Source] Source for HealthySource[S] with fn fill(self, buf) {
  errdefer zero_bytes(buf, 0, buf.length())
  self.source.fill(buf)
  for i in 0..<buf.length() {
    let b = buf[i]
    self.rct.feed(b)
    self.apt.feed(b)
  }
}

///|
/// Run the NIST SP 800-90B §4.3 1024-sample power-up health test and return the
/// initialized `HealthySource` ready for continuous monitoring.
pub fn[S : Source] startup_test(
  source : S,
  min_entropy_bits~ : Double = 1.0,
  alpha_exp~ : Int32 = 20,
  window~ : Int32 = 512,
) -> HealthySource[S] raise Unavailable {
  let hs = HealthySource::new(source, min_entropy_bits~, alpha_exp~, window~)
  let buf = FixedArray::make(1024, b'\x00')
  defer zero_bytes(buf, 0, buf.length())
  Source::fill(hs, buf)
  hs
}

///|
/// NIST SP 800-90B §6.3.1 Most Common Value (MCV) min-entropy lower bound
/// estimator (bits per byte sample, 99% confidence upper bound `z = 2.576`).
pub fn min_entropy_mcv(samples : BytesView) -> Double {
  let total = samples.length()
  if total == 0 {
    abort("moonseed.min_entropy_mcv: empty sample slice")
  }
  if total == 1 {
    return 0.0
  }
  let counts = FixedArray::make(256, 0)
  let mut max_count = 0
  for i in 0..<total {
    let idx = samples[i].to_int()
    let c = counts[idx] + 1
    counts[idx] = c
    if c > max_count {
      max_count = c
    }
  }
  let n = total.to_double()
  let p_hat = max_count.to_double() / n
  let margin = 2.576 * (p_hat * (1.0 - p_hat) / (n - 1.0)).sqrt()
  let p_upper = if p_hat + margin > 1.0 { 1.0 } else { p_hat + margin }
  if p_upper <= 0.0 {
    8.0
  } else {
    let h = -@math.log2(p_upper)
    if h < 0.0 {
      0.0
    } else if h > 8.0 {
      8.0
    } else {
      h
    }
  }
}
