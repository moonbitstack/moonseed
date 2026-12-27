///|
priv struct Prng {
  mut state : UInt64
}

///|
impl @moonseed.Source for Prng with fn fill(self, buf) {
  for i in 0..<buf.length() {
    self.state = self.state * 6364136223846793005UL + 1442695040888963407UL
    buf[i] = (self.state >> 56).to_byte()
  }
}

///|
priv struct ConstSource {
  value : Byte
}

///|
impl @moonseed.Source for ConstSource with fn fill(self, buf) {
  for i in 0..<buf.length() {
    buf[i] = self.value
  }
}

///|
test "rct_cutoff matches NIST SP 800-90B alpha=2^-20" {
  assert_eq(@moonseed.rct_cutoff(min_entropy_bits=1.0), 21)
  assert_eq(@moonseed.rct_cutoff(min_entropy_bits=2.0), 11)
  assert_eq(@moonseed.rct_cutoff(min_entropy_bits=4.0), 6)
  assert_eq(@moonseed.rct_cutoff(min_entropy_bits=8.0), 4)
  assert_eq(@moonseed.rct_cutoff(min_entropy_bits=1.0, alpha_exp=30), 31)
}

///|
test "Rct triggers on exact C-th identical byte and resets on change" {
  let rct = @moonseed.Rct::new(min_entropy_bits=8.0)
  // C = 4: three identical bytes pass, changing resets the run.
  rct.feed(b'\xaa')
  rct.feed(b'\xaa')
  rct.feed(b'\xaa')
  rct.feed(b'\xbb')
  rct.feed(b'\xaa')
  rct.feed(b'\xaa')
  rct.feed(b'\xaa')
  let err = try {
    rct.feed(b'\xaa')
    None
  } catch {
    e => Some(e)
  }
  assert_eq(err, Some(@moonseed.Unavailable::Failed("rct")))
}

///|
test "apt_cutoff matches NIST SP 800-90B W=512 alpha=2^-20" {
  let c1 = @moonseed.apt_cutoff(min_entropy_bits=1.0, window=512, alpha_exp=20)
  let c2 = @moonseed.apt_cutoff(min_entropy_bits=2.0, window=512, alpha_exp=20)
  let c4 = @moonseed.apt_cutoff(min_entropy_bits=4.0, window=512, alpha_exp=20)
  let c8 = @moonseed.apt_cutoff(min_entropy_bits=8.0, window=512, alpha_exp=20)
  // Exact binomial tail P(Bin(511, 2^-H) >= C - 1) <= 2^-20.
  assert_eq(c1, 311)
  assert_eq(c2, 178)
  assert_eq(c4, 63)
  assert_eq(c8, 14)
}

///|
test "Apt triggers on biased window and passes uniform stream" {
  let apt = @moonseed.Apt::new(min_entropy_bits=8.0, window=512, alpha_exp=20)
  let c = apt.cutoff
  // Feed anchor then c - 2 more matching bytes (total c - 1), fill rest of window with distinct bytes.
  apt.feed(b'\x42')
  for _ in 0..<(c - 2) {
    apt.feed(b'\x42')
  }
  for i in 0..<(512 - (c - 1)) {
    let b = (i % 200 + 10).to_byte()
    apt.feed(if b == b'\x42' { b'\x43' } else { b })
  }
  // New window starts fresh: trigger failure on c-th anchor.
  apt.feed(b'\x99')
  for _ in 0..<(c - 2) {
    apt.feed(b'\x99')
  }
  let err = try {
    apt.feed(b'\x99')
    None
  } catch {
    e => Some(e)
  }
  assert_eq(err, Some(@moonseed.Unavailable::Failed("apt")))
}

///|
test "HealthySource accepts uniform PRNG stream and wipes buffer on failure" {
  let hs = @moonseed.HealthySource::new(
    Prng::{ state: 0x123456789ABCDEF0UL, },
    min_entropy_bits=4.0,
  )
  let buf = FixedArray::make(256, b'\x00')
  for _ in 0..<200 {
    @moonseed.Source::fill(hs, buf)
  }
  let bad = @moonseed.HealthySource::new(
    ConstSource::{ value: b'\xff', },
    min_entropy_bits=8.0,
  )
  let out = FixedArray::make(16, b'\x55')
  let err = try {
    @moonseed.Source::fill(bad, out)
    None
  } catch {
    e => Some(e)
  }
  assert_eq(err, Some(@moonseed.Unavailable::Failed("rct")))
  for b in out {
    assert_eq(b, b'\x00')
  }
}

///|
test "startup_test succeeds on healthy source and fails on stuck source" {
  let hs = @moonseed.startup_test(
    Prng::{ state: 0xDEADBEEFCAFEBABEUL, },
    min_entropy_bits=4.0,
  )
  let out = @moonseed.bytes(32, hs)
  assert_eq(out.length(), 32)
  let err = try {
    ignore(
      @moonseed.startup_test(
        ConstSource::{ value: b'\x00', },
        min_entropy_bits=1.0,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  assert_eq(err, Some(@moonseed.Unavailable::Failed("rct")))
}

///|
test "min_entropy_mcv matches NIST SP 800-90B §6.3.1 formula" {
  let constant = Bytes::make(1000, b'\x07')
  let h_const = @moonseed.min_entropy_mcv(constant)
  assert_true(h_const == 0.0)
  let balanced = FixedArray::make(1000, b'\x00')
  for i in 0..<1000 {
    balanced[i] = (i % 2).to_byte()
  }
  let h_bin = @moonseed.min_entropy_mcv(Bytes::from_array(balanced[:]))
  // p_hat = 0.5, margin = 2.576 * sqrt(0.25 / 999) = 0.04074986...
  // p_u = 0.54074986..., -log2(p_u) = 0.886966...
  let expected = 0.886966
  assert_true((h_bin - expected).abs() < 1.0e-5)
  let uniform = FixedArray::make(2560, b'\x00')
  for i in 0..<2560 {
    uniform[i] = (i % 256).to_byte()
  }
  let h_unif = @moonseed.min_entropy_mcv(Bytes::from_array(uniform[:]))
  assert_true(h_unif > 6.5 && h_unif <= 8.0)
}

///|
test "panic rct_cutoff rejects non-positive entropy" {
  ignore(@moonseed.rct_cutoff(min_entropy_bits=0.0))
}

///|
test "panic min_entropy_mcv rejects empty slice" {
  ignore(@moonseed.min_entropy_mcv(b""))
}
