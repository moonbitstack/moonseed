///|
/// Choose a uniformly random element from `items`, or return `None` when empty.
///
/// Mirrors Python `secrets.choice` without hidden global state.
pub fn[S : Source, T] choice(
  items : ArrayView[T],
  source : S,
) -> T? raise Unavailable {
  let len = items.length()
  if len == 0 {
    return None
  }
  if len == 1 {
    return Some(items[0])
  }
  let idx = range_u64(len.to_uint64(), source).to_int()
  Some(items[idx])
}

///|
/// Compare two byte slices in constant time for equal lengths.
///
/// Mirrors Python `secrets.compare_digest`: accumulates XOR differences across
/// all bytes without short-circuiting on the first mismatch.
pub fn compare_digest(a : BytesView, b : BytesView) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i in 0..<a.length() {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}
