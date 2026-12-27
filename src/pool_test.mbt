///|
priv struct BiasedSource {
  mut state : UInt64
}

///|
/// Emits bytes where each bit is independently `1` with probability ~0.75.
impl @moonseed.Source for BiasedSource with fn fill(self, buf) {
  for i in 0..<buf.length() {
    let mut b = 0
    for _ in 0..<8 {
      self.state = self.state * 6364136223846793005UL + 1442695040888963407UL
      let bit = if ((self.state >> 62) & 3UL) == 0UL { 0 } else { 1 }
      b = (b << 1) | bit
    }
    buf[i] = b.to_byte()
  }
}

///|
test "Mixer XORs multiple sources and preserves entropy when one is constant" {
  let s1 : &@moonseed.Source = @moonseed.Replay::new(b"\x00\x00\x00\x00")
  let s2 : &@moonseed.Source = @moonseed.Replay::new(b"\x12\x34\x56\x78")
  let mixer = @moonseed.Mixer::new([s1, s2])
  assert_eq(mixer.len(), 2)
  assert_eq(@moonseed.bytes(4, mixer), b"\x12\x34\x56\x78")
  let m2 = @moonseed.Mixer::new([
    @moonseed.Replay::new(b"\xaa\x55"),
    @moonseed.Replay::new(b"\x0f\xf0"),
  ])
  assert_eq(@moonseed.bytes(2, m2), b"\xa5\xa5")
}

///|
test "Mixer wipes buffer if any source fails" {
  let good : &@moonseed.Source = @moonseed.Replay::new(b"\x11\x22\x33\x44")
  let bad : &@moonseed.Source = @moonseed.Replay::new(b"\xaa")
  let mixer = @moonseed.Mixer::new([good, bad])
  let out = FixedArray::make(4, b'\xff')
  let err = try {
    mixer.fill(out)
    None
  } catch {
    e => Some(e)
  }
  assert_eq(err, Some(@moonseed.Unavailable::Exhausted))
  assert_eq(out, [b'\x00', b'\x00', b'\x00', b'\x00'])
}

///|
test "debiased_bytes extracts Von Neumann pairs accurately" {
  // 0x6C = 01_10_11_00 -> pairs: 01->0, 10->1, 11->skip, 00->skip
  // Four bytes of 0x6C yield 8 bits: 01010101 = 0x55.
  let src = @moonseed.Replay::new(b"\x6c\x6c\x6c\x6c")
  assert_eq(@moonseed.debiased_bytes(1, src), b"\x55")
  assert_eq(@moonseed.debiased_bytes(0, @moonseed.Replay::new(b"")), b"")
}

///|
test "debiased_bytes balances 75 percent biased Bernoulli stream" {
  let out = @moonseed.debiased_bytes(512, BiasedSource::{ state: 0x243F6A88UL, })
  let mut ones = 0
  let total = out.length() * 8
  for b in out {
    ones += b.to_int().popcnt()
  }
  let ratio = ones.to_double() / total.to_double()
  assert_true((ratio - 0.5).abs() < 0.04)
}

///|
test "panic Mixer rejects empty source list" {
  ignore(@moonseed.Mixer::new([]))
}
