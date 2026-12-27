///|
/// Overwrite `buf[offset..<offset + len]` with zero bytes.
fn zero_bytes(buf : FixedArray[Byte], offset : Int32, len : Int32) -> Unit {
  for i in 0..<len {
    buf[offset + i] = b'\x00'
  }
}

///|
/// Fill `buf[offset..<offset + len]` from `source`, zeroing the target slice
/// and temporary buffer if `source.fill` fails for any reason.
pub fn[S : Source] fill_slice(
  buf : FixedArray[Byte],
  source : S,
  offset~ : Int32 = 0,
  len? : Int32,
) -> Unit raise Unavailable {
  let actual = match len {
    Some(n) => n
    None => buf.length() - offset
  }
  if offset < 0 || actual < 0 || offset + actual > buf.length() {
    abort("moonseed.fill_slice: slice out of bounds")
  }
  if actual == 0 {
    return
  }
  let tmp = FixedArray::make(actual, b'\x00')
  defer zero_bytes(tmp, 0, actual)
  errdefer zero_bytes(buf, offset, actual)
  source.fill(tmp)
  for i in 0..<actual {
    buf[offset + i] = tmp[i]
  }
}

///|
/// An opaque secret seed buffer that supports explicit zeroing on drop/exit.
struct SecretSeed {
  buf : FixedArray[Byte]
  mut wiped : Bool
}

///|
/// Allocate a `SecretSeed` filled with `n` bytes from `source`.
pub fn[S : Source] SecretSeed::from_source(
  n : Int32,
  source : S,
) -> SecretSeed raise Unavailable {
  if n < 0 {
    abort("moonseed.SecretSeed::from_source: negative length, \{n}")
  }
  let buf = FixedArray::make(n, b'\x00')
  errdefer zero_bytes(buf, 0, n)
  source.fill(buf)
  { buf, wiped: false, }
}

///|
/// Copy `data` into a managed `SecretSeed` buffer.
pub fn SecretSeed::from_bytes(data : BytesView) -> SecretSeed {
  let buf = FixedArray::makei(data.length(), i => data[i])
  { buf, wiped: false, }
}

///|
/// Length of the seed buffer in bytes.
pub fn SecretSeed::len(self : SecretSeed) -> Int32 {
  self.buf.length()
}

///|
/// Whether this seed buffer has been wiped to zeros.
pub fn SecretSeed::is_wiped(self : SecretSeed) -> Bool {
  self.wiped
}

///|
/// Read-only view of the underlying seed bytes.
pub fn SecretSeed::view(self : SecretSeed) -> ArrayView[Byte] {
  self.buf[:]
}

///|
/// Overwrite every byte in the seed buffer with zero and mark it wiped.
pub fn SecretSeed::wipe(self : SecretSeed) -> Unit {
  zero_bytes(self.buf, 0, self.buf.length())
  self.wiped = true
}

///|
/// Run `f` with a freshly drawn `n`-byte `SecretSeed` and wipe the seed buffer
/// automatically via lexical `defer` on both normal return and error unwinding.
pub fn[S : Source, R] with_seed(
  n : Int32,
  source : S,
  f : (SecretSeed) -> R raise,
) -> R raise {
  let seed = SecretSeed::from_source(n, source)
  defer seed.wipe()
  f(seed)
}
