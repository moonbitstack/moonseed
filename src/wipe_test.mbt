///|
priv struct FailAfter {
  limit : Int32
  mut written : Int32
}

///|
impl @moonseed.Source for FailAfter with fn fill(self, buf) {
  for i in 0..<buf.length() {
    if self.written >= self.limit {
      raise Failed("injected failure")
    }
    buf[i] = (i + 1).to_byte()
    self.written += 1
  }
}

///|
test "fill_slice fills target range and preserves neighbours" {
  let buf = FixedArray::make(8, b'\xaa')
  let src = @moonseed.Replay::new(b"\x01\x02\x03\x04")
  @moonseed.fill_slice(buf, src, offset=2, len=4)
  assert_eq(buf, [
    b'\xaa', b'\xaa', b'\x01', b'\x02', b'\x03', b'\x04', b'\xaa', b'\xaa',
  ])
  assert_eq(src.remaining(), 0)
}

///|
test "fill_slice zeroes target slice when source fails mid-write" {
  let buf = FixedArray::make(8, b'\xff')
  let src = FailAfter::{ limit: 2, written: 0, }
  let err = try {
    @moonseed.fill_slice(buf, src, offset=2, len=4)
    None
  } catch {
    e => Some(e)
  }
  assert_eq(err, Some(@moonseed.Unavailable::Failed("injected failure")))
  assert_eq(buf, [
    b'\xff', b'\xff', b'\x00', b'\x00', b'\x00', b'\x00', b'\xff', b'\xff',
  ])
}

///|
test "SecretSeed explicit wipe clears buffer" {
  let seed = @moonseed.SecretSeed::from_bytes(b"\xde\xad\xbe\xef")
  assert_eq(seed.len(), 4)
  assert_true(!seed.is_wiped())
  assert_eq(seed.view()[0], b'\xde')
  seed.wipe()
  assert_true(seed.is_wiped())
  for b in seed.view() {
    assert_eq(b, b'\x00')
  }
}

///|
test "with_seed wipes seed on normal return and error unwind" {
  let mut captured : @moonseed.SecretSeed? = None
  let src = @moonseed.Replay::new(b"\x11\x22\x33\x44")
  let got = @moonseed.with_seed(4, src, seed => {
    captured = Some(seed)
    seed.view()[0].to_int() + seed.view()[3].to_int()
  })
  assert_eq(got, 0x55)
  guard captured is Some(s1) else { fail("expected captured seed") }
  assert_true(s1.is_wiped())
  for b in s1.view() {
    assert_eq(b, b'\x00')
  }
  let mut captured2 : @moonseed.SecretSeed? = None
  let src2 = @moonseed.Replay::new(b"\xaa\xbb\xcc\xdd")
  let failed = try {
    @moonseed.with_seed(4, src2, seed => {
      captured2 = Some(seed)
      raise @moonseed.Unavailable::Failed("boom")
    })
    false
  } catch {
    @moonseed.Unavailable::Failed("boom") => true
    _ => false
  }
  assert_true(failed)
  guard captured2 is Some(s2) else { fail("expected captured seed on error") }
  assert_true(s2.is_wiped())
  for b in s2.view() {
    assert_eq(b, b'\x00')
  }
}

///|
test "panic fill_slice rejects out of bounds slice" {
  let buf = FixedArray::make(4, b'\x00')
  @moonseed.fill_slice(buf, @moonseed.Replay::new(b"\x01\x02"), offset=3, len=2)
}
