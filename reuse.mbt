///|
priv struct ReuseSpan {
  old_start : Int64
  old_end : Int64
  new_start : Int64
  new_end : Int64
  delta_after : Int64
}

///|
priv struct ReuseQuery {
  target_old : Int32
  new_offset : Int32
  lookahead_len : Int32
  expected_kind : SyntaxKind?
}

///|
/// Incremental reparse cursor mapping new-document offsets back onto an
/// immutable previous `GreenNode` tree in `O(log E)` so unchanged subtrees can
/// be reused verbatim via `GreenNodeBuilder::reuse_node`.
///
/// ### Soundness Invariant (Lookahead-High-Water Guard)
/// A candidate `GreenNode` spanning old-document range `[old_start, old_end)`
/// (corresponding to new-document range `[new_offset, new_end)`) is reusable
/// with parser lookahead margin `lookahead_len` **if and only if**:
/// - `new_offset` maps to `old_start` (outside every edit, and not on
///   an edit boundary when `strict_boundary` is `true`).
/// - Let `effective_new_end = max(new_end + lookahead_len, lookahead_high_water)`
///   and `extra = effective_new_end - new_end` (`>= 0`).
///   The extended old-document span `[old_start, old_end + extra)` does **not**
///   overlap any edit (and does not touch any edit boundary when
///   `strict_boundary` is `true`, nor contain any pure insertion point).
struct ReuseCursor {
  old_root : GreenNode
  mappings : FixedArray[ReuseSpan]
  strict_boundary : Bool
  mut lookahead_high_water : TextSize
}

///|
/// Builds a `ReuseCursor` over `old_root` for a batch of non-overlapping edits
/// in old-document coordinates.
///
/// When `strict_boundary` is `true` (default), subtrees merely touching an edit
/// boundary are treated as damaged to stay safe under token merging/splitting.
pub fn ReuseCursor::new(
  old_root : GreenNode,
  edits : ArrayView[TextEdit],
  strict_boundary~ : Bool = true,
) -> ReuseCursor raise CoppiceError {
  let sorted = validate_and_sort_edits(edits, doc_len=old_root.text_len())
  let mut cumulative_delta : Int64 = 0L
  let mappings : Array[ReuseSpan] = Array(capacity=sorted.length())
  for edit in sorted {
    if edit.is_noop() {
      continue
    }
    let os = edit.range.start().to_int().to_int64()
    let oe = edit.range.end().to_int().to_int64()
    let ns = os + cumulative_delta
    let repl_len = edit.replacement.length().to_int64()
    let ne = ns + repl_len
    cumulative_delta += repl_len - (oe - os)
    mappings.push({
      old_start: os,
      old_end: oe,
      new_start: ns,
      new_end: ne,
      delta_after: cumulative_delta,
    })
  }
  {
    old_root,
    mappings: FixedArray::makei(mappings.length(), i => mappings[i]),
    strict_boundary,
    lookahead_high_water: TextSize::zero(),
  }
}

///|
/// Monotonically advances the parser's lookahead high-water offset in
/// new-document UTF-16 coordinates.
///
/// Any candidate reuse at an offset whose extended span or high-water mark
/// reaches an edit will be rejected until the parser advances past the edit.
pub fn ReuseCursor::record_lookahead(
  self : ReuseCursor,
  new_offset : TextSize,
) -> Unit {
  if new_offset > self.lookahead_high_water {
    self.lookahead_high_water = new_offset
  }
}

///|
/// Returns the current parser lookahead high-water offset in new-document
/// UTF-16 coordinates.
pub fn ReuseCursor::lookahead_high_water(self : ReuseCursor) -> TextSize {
  self.lookahead_high_water
}

///|
/// Resets the parser lookahead high-water offset (defaults to `0`).
pub fn ReuseCursor::reset_lookahead(
  self : ReuseCursor,
  offset~ : TextSize = TextSize::zero(),
) -> Unit {
  self.lookahead_high_water = offset
}

///|
fn ReuseCursor::new_doc_len(self : ReuseCursor) -> Int64 {
  let len = self.mappings.length()
  let total_delta = if len == 0 {
    0L
  } else {
    self.mappings[len - 1].delta_after
  }
  self.old_root.text_len().to_int().to_int64() + total_delta
}

///|
/// Returns the maximum new-document exclusive end offset `limit` reachable from
/// `new_offset` without crossing (or, under `strict_boundary`, touching) an
/// edit, or `None` if `new_offset` itself is damaged or immediately blocked
/// (including when `lookahead_high_water` exceeds `limit`).
pub fn ReuseCursor::safe_reuse_end(
  self : ReuseCursor,
  new_offset : TextSize,
) -> TextSize? {
  guard self.old_offset_of(new_offset) is Some(_) else { return None }
  let no = new_offset.to_int().to_int64()
  let len = self.mappings.length()
  let new_doc_len = self.new_doc_len()
  let limit : Int64 = if len == 0 {
    new_doc_len
  } else {
    let mut lo = 0
    let mut hi = len
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      if self.mappings[mid].new_end < no {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    while lo < len {
      if self.mappings[lo].new_end == no {
        lo += 1
      } else {
        break
      }
    }
    if lo >= len {
      new_doc_len
    } else {
      let span = self.mappings[lo]
      let is_pure_insert = span.old_start == span.old_end
      if self.strict_boundary || is_pure_insert {
        span.new_start - 1L
      } else {
        span.new_start
      }
    }
  }
  let hw = self.lookahead_high_water.to_int().to_int64()
  if limit < no || hw > limit {
    None
  } else {
    Some(clamp_int64_to_text_size(limit))
  }
}

///|
/// Maps a new-document UTF-16 offset back to its corresponding old-document
/// offset in `O(log E)`, returning `None` if `new_offset` lies inside a
/// replaced region (or on its boundary when `strict_boundary` is `true`).
pub fn ReuseCursor::old_offset_of(
  self : ReuseCursor,
  new_offset : TextSize,
) -> TextSize? {
  let no = new_offset.to_int().to_int64()
  let old_doc_len = self.old_root.text_len().to_int().to_int64()
  let len = self.mappings.length()
  if len == 0 {
    return if no >= 0L && no <= old_doc_len {
      Some(TextSize::from_int(no.to_int()))
    } else {
      None
    }
  }
  let mut lo = 0
  let mut hi = len
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if self.mappings[mid].new_end < no {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  let delta = if lo > 0 { self.mappings[lo - 1].delta_after } else { 0L }
  if lo < len {
    let mut idx = lo
    let cur = self.mappings[idx]
    if no >= cur.new_start {
      if no < cur.new_end {
        return None
      }
      if self.strict_boundary {
        return None
      }
      let mut last_delta = cur.delta_after
      idx += 1
      while idx < len {
        let adj = self.mappings[idx]
        if adj.new_start != no {
          break
        }
        if no < adj.new_end {
          return None
        }
        last_delta = adj.delta_after
        idx += 1
      }
      let old_off = no - last_delta
      return if old_off >= 0L && old_off <= old_doc_len {
        Some(TextSize::from_int(old_off.to_int()))
      } else {
        None
      }
    }
  }
  let old_off = no - delta
  if old_off >= 0L && old_off <= old_doc_len {
    Some(TextSize::from_int(old_off.to_int()))
  } else {
    None
  }
}

///|
fn ReuseCursor::is_range_clean(
  self : ReuseCursor,
  old_start : Int64,
  old_end : Int64,
) -> Bool {
  let len = self.mappings.length()
  if len == 0 {
    return true
  }
  let mut lo = 0
  let mut hi = len
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if self.mappings[mid].old_end < old_start {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  if lo >= len {
    return true
  }
  let m = self.mappings[lo]
  if self.strict_boundary {
    old_end < m.old_start || old_start > m.old_end
  } else {
    let mut idx = lo
    while idx < len {
      let cur = self.mappings[idx]
      if cur.old_start > old_end {
        break
      }
      if cur.old_start == cur.old_end {
        if old_start < cur.old_start && cur.old_start <= old_end {
          return false
        }
      } else if old_start < cur.old_end && cur.old_start < old_end {
        return false
      }
      idx += 1
    }
    true
  }
}

///|
fn ReuseCursor::find_reusable(
  self : ReuseCursor,
  node : GreenNode,
  node_start : Int32,
  is_root : Bool,
  query : ReuseQuery,
) -> GreenNode? {
  let node_len = node.text_len().to_int()
  let node_end = node_start + node_len
  if !is_root && node_start == query.target_old && !node.text_len().is_zero() {
    let node_new_end : Int64 = query.new_offset.to_int64() + node_len.to_int64()
    let margin_new_end : Int64 = node_new_end + query.lookahead_len.to_int64()
    let hw : Int64 = self.lookahead_high_water.to_int().to_int64()
    let effective_new_end = if hw > margin_new_end {
      hw
    } else {
      margin_new_end
    }
    let checked_old_end : Int64 = node_end.to_int64() +
      (effective_new_end - node_new_end)
    if effective_new_end <= self.new_doc_len() &&
      self.is_range_clean(node_start.to_int64(), checked_old_end) {
      match query.expected_kind {
        None => return Some(node)
        Some(k) => if node.kind() == k { return Some(node) }
      }
    }
  }
  if query.target_old < node_start || query.target_old >= node_end {
    return None
  }
  let rel = TextSize::from_int(query.target_old - node_start)
  match node.child_at_offset(rel) {
    Some((_, GreenChild::Node(rel_offset~, node=child))) =>
      self.find_reusable(child, node_start + rel_offset.to_int(), false, query)
    _ => None
  }
}

///|
/// Finds the largest undamaged `GreenNode` in `old_root` starting at the old
/// offset corresponding to `new_offset` with `kind() == expected_kind`,
/// verifying that neither the node's span nor its lookahead margin
/// (`max(node_new_end + lookahead_len, lookahead_high_water)`) overlaps any edit.
pub fn ReuseCursor::try_reuse(
  self : ReuseCursor,
  new_offset : TextSize,
  expected_kind : SyntaxKind,
  lookahead_len~ : TextSize = TextSize::zero(),
) -> GreenNode? {
  match self.old_offset_of(new_offset) {
    None => None
    Some(old_off) =>
      self.find_reusable(self.old_root, 0, true, {
        target_old: old_off.to_int(),
        new_offset: new_offset.to_int(),
        lookahead_len: lookahead_len.to_int(),
        expected_kind: Some(expected_kind),
      })
  }
}

///|
/// Returns `true` if a `GreenNode` with `kind() == expected_kind` can be safely
/// reused at `new_offset` under `lookahead_len` and the cursor's current
/// `lookahead_high_water`.
pub fn ReuseCursor::can_reuse_with_lookahead(
  self : ReuseCursor,
  new_offset : TextSize,
  expected_kind : SyntaxKind,
  lookahead_len : TextSize,
) -> Bool {
  self.try_reuse(new_offset, expected_kind, lookahead_len~) is Some(_)
}

///|
/// Finds the largest undamaged non-root `GreenNode` starting at the old offset
/// corresponding to `new_offset`, regardless of kind, guarded by `lookahead_len`
/// and the cursor's `lookahead_high_water`.
pub fn ReuseCursor::try_reuse_any(
  self : ReuseCursor,
  new_offset : TextSize,
  lookahead_len~ : TextSize = TextSize::zero(),
) -> GreenNode? {
  match self.old_offset_of(new_offset) {
    None => None
    Some(old_off) =>
      self.find_reusable(self.old_root, 0, true, {
        target_old: old_off.to_int(),
        new_offset: new_offset.to_int(),
        lookahead_len: lookahead_len.to_int(),
        expected_kind: None,
      })
  }
}
