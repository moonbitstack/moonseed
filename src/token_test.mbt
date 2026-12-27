///|
test "choice handles empty, singleton, and multi-element slices" {
  let empty : Array[Int32] = []
  assert_eq(@moonseed.choice(empty[:], @moonseed.Replay::new(b"")), None)
  let single = [42]
  let r0 = @moonseed.Replay::new(b"\xff")
  assert_eq(@moonseed.choice(single[:], r0), Some(42))
  assert_eq(r0.remaining(), 1)
  let items = ["a", "b", "c", "d"]
  let r1 = @moonseed.Replay::new(b"\x80\x00\x00\x00\x00\x00\x00\x00")
  assert_eq(@moonseed.choice(items[:], r1), Some("c"))
}

///|
test "compare_digest checks equality and all mismatch positions" {
  assert_true(@moonseed.compare_digest(b"", b""))
  assert_true(@moonseed.compare_digest(b"hello world", b"hello world"))
  assert_true(!@moonseed.compare_digest(b"hello", b"hello!"))
  assert_true(!@moonseed.compare_digest(b"Xello", b"hello"))
  assert_true(!@moonseed.compare_digest(b"heXlo", b"hello"))
  assert_true(!@moonseed.compare_digest(b"hellX", b"hello"))
}
