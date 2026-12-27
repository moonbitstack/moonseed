///|
/// XOR combiner over multiple independent entropy sources.
///
/// The output remains unpredictable as long as at least one constituent source
/// is unpredictable and independent of the others.
struct Mixer {
  sources : Array[&Source]
}

///|
/// Construct a `Mixer` from one or more independent entropy sources.
///
/// Aborts when `sources` is empty.
pub fn Mixer::new(sources : Array[&Source]) -> Mixer {
  if sources.is_empty() {
    abort("moonseed.Mixer::new: requires at least one source")
  }
  { sources, }
}

///|
/// Number of constituent sources combined by this mixer.
pub fn Mixer::len(self : Mixer) -> Int32 {
  self.sources.length()
}

///|
/// Fill `buf` with the bitwise XOR of every constituent source's output.
/// Zeroes `buf` and the temporary buffer if any source fails.
pub impl Source for Mixer with fn fill(self, buf) {
  let n = buf.length()
  if n == 0 {
    return
  }
  zero_bytes(buf, 0, n)
  let tmp = FixedArray::make(n, b'\x00')
  defer zero_bytes(tmp, 0, n)
  for src in self.sources {
    errdefer zero_bytes(buf, 0, n)
    src.fill(tmp)
    for i in 0..<n {
      buf[i] = (buf[i].to_int() ^ tmp[i].to_int()).to_byte()
    }
  }
}

///|
pub extend Mixer with Source::{fill}

///|
/// Draw `n` debiased bytes from `source` using the Von Neumann bit-pair
/// extractor: `(0, 1)` emits bit `0`, `(1, 0)` emits bit `1`, and `(0, 0)` or
/// `(1, 1)` are discarded.
///
/// Aborts on negative `n`.
pub fn[S : Source] debiased_bytes(
  n : Int32,
  source : S,
) -> Bytes raise Unavailable {
  if n < 0 {
    abort("moonseed.debiased_bytes: negative length, \{n}")
  }
  if n == 0 {
    return b""
  }
  let out = FixedArray::make(n, b'\x00')
  let mut out_idx = 0
  let mut acc = 0
  let mut bits = 0
  let raw = FixedArray::make(64, b'\x00')
  defer zero_bytes(raw, 0, raw.length())
  while out_idx < n {
    let remaining_bits = (n - out_idx) * 8 - bits
    // Expected raw bytes needed at p=0.5 is remaining_bits/2; cap at chunk size.
    let need = (remaining_bits + 1) / 2
    let chunk = if need < 1 { 1 } else if need > 64 { 64 } else { need }
    let view_buf = if chunk == 64 {
      raw
    } else {
      FixedArray::make(chunk, b'\x00')
    }
    source.fill(view_buf)
    for i in 0..<chunk {
      let b = view_buf[i].to_int()
      for shift = 6; shift >= 0; shift = shift - 2 {
        let pair = (b >> shift) & 0x03
        if pair == 1 || pair == 2 {
          let bit = if pair == 2 { 1 } else { 0 }
          acc = (acc << 1) | bit
          bits += 1
          if bits == 8 {
            out[out_idx] = acc.to_byte()
            out_idx += 1
            acc = 0
            bits = 0
            if out_idx == n {
              if chunk != 64 {
                zero_bytes(view_buf, 0, chunk)
              }
              return Bytes::from_array(out[:])
            }
          }
        }
      }
    }
    if chunk != 64 {
      zero_bytes(view_buf, 0, chunk)
    }
  }
  Bytes::from_array(out[:])
}
