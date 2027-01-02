///|
priv struct Anchor {
  old_idx : Int32
  new_idx : Int32
}

///|
priv struct DiffWindow {
  old_start : Int32
  old_end : Int32
  new_start : Int32
  new_end : Int32
}

///|
priv struct HashOccurrence {
  count : Int32
  idx : Int32
}

///|
fn append_children_text(
  node : GreenNode,
  start : Int32,
  end : Int32,
  buf : StringBuilder,
) -> Unit {
  for i in start..<end {
    match node.child_at(i) {
      Some(ch) => ch.write_text(buf)
      None => ()
    }
  }
}

///|
fn green_slice_equals_rec(
  node : GreenNode,
  node_start : Int32,
  target_start : Int32,
  target_end : Int32,
  expected : String,
  pos : Ref[Int32],
) -> Bool {
  let count = node.children_count()
  if count == 0 || pos.val >= expected.length() {
    return true
  }
  let start_in_node = if target_start > node_start {
    target_start - node_start
  } else {
    0
  }
  let mut i = match
    find_child_index_at(node, TextSize::from_int(start_in_node)) {
    Some(idx) => idx
    None => return true
  }
  while i < count && pos.val < expected.length() {
    match node.child_at(i) {
      None => break
      Some(ch) => {
        let ch_start = node_start + ch.rel_offset().to_int()
        if ch_start >= target_end {
          break
        }
        let ch_len = ch.text_len().to_int()
        let ch_end = ch_start + ch_len
        if ch_end > target_start {
          match ch {
            GreenChild::Token(token~, ..) => {
              let text = token.text()
              let ov_start = if target_start > ch_start {
                target_start
              } else {
                ch_start
              }
              let ov_end = if target_end < ch_end { target_end } else { ch_end }
              let tok_off = ov_start - ch_start
              let ov_len = ov_end - ov_start
              for k in 0..<ov_len {
                if text.code_unit_at(tok_off + k) !=
                  expected.code_unit_at(pos.val + k) {
                  return false
                }
              }
              pos.val += ov_len
            }
            GreenChild::Node(node=child_node, ..) =>
              if !green_slice_equals_rec(
                  child_node, ch_start, target_start, target_end, expected, pos,
                ) {
                return false
              }
          }
        }
      }
    }
    i += 1
  }
  true
}

///|
fn green_slice_equals(
  old_root : GreenNode,
  start : TextSize,
  expected : String,
) -> Bool {
  let s = start.to_int()
  let total = old_root.text_len().to_int()
  let exp_len = expected.length()
  if s > total || total - s < exp_len {
    return false
  }
  let e = s + exp_len
  let pos : Ref[Int32] = { val: 0, }
  green_slice_equals_rec(old_root, 0, s, e, expected, pos) && pos.val == exp_len
}

///|
priv struct DiffBuffer {
  old_root : GreenNode
  edits : Array[TextEdit]
  mut has_pending : Bool
  mut pending_start : TextSize
  mut pending_end : TextSize
  mut pending_repl : StringBuilder
}

///|
fn DiffBuffer::new(old_root : GreenNode) -> DiffBuffer {
  {
    old_root,
    edits: [],
    has_pending: false,
    pending_start: TextSize::zero(),
    pending_end: TextSize::zero(),
    pending_repl: StringBuilder(),
  }
}

///|
fn DiffBuffer::flush(self : DiffBuffer) -> Unit {
  if !self.has_pending {
    return
  }
  self.has_pending = false
  let range = TextRange::new(self.pending_start, self.pending_end)
  let repl = self.pending_repl.to_string()
  if range.is_empty() && repl.is_empty() {
    return
  }
  if range.length().to_int() == repl.length() &&
    green_slice_equals(self.old_root, range.start(), repl) {
    return
  }
  self.edits.push(TextEdit::new(range, repl))
}

///|
fn DiffBuffer::push(
  self : DiffBuffer,
  range : TextRange,
  replacement : String,
) -> Unit {
  if range.is_empty() && replacement.is_empty() {
    return
  }
  if self.has_pending && self.pending_end == range.start() {
    self.pending_end = range.end()
    self.pending_repl.write_string(replacement)
    return
  }
  self.flush()
  self.has_pending = true
  self.pending_start = range.start()
  self.pending_end = range.end()
  self.pending_repl = StringBuilder()
  self.pending_repl.write_string(replacement)
}

///|
fn children_equal(a : GreenChild, b : GreenChild) -> Bool {
  a.kind() == b.kind() &&
  a.text_len() == b.text_len() &&
  a.hash64() == b.hash64() &&
  a.to_element() == b.to_element()
}

///|
/// Computes Patience LIS anchors over matching unique children in `O(N log N)`.
fn patience_anchors(
  old_node : GreenNode,
  new_node : GreenNode,
  win : DiffWindow,
) -> Array[Anchor] {
  let old_counts : Map[UInt64, HashOccurrence] = Map([])
  for i in win.old_start..<win.old_end {
    let ch = old_node.child_at(i).unwrap()
    let h = ch.hash64()
    match old_counts.get(h) {
      Some(occ) => old_counts[h] = { count: occ.count + 1, idx: i, }
      None => old_counts[h] = { count: 1, idx: i, }
    }
  }
  let new_counts : Map[UInt64, HashOccurrence] = Map([])
  for j in win.new_start..<win.new_end {
    let ch = new_node.child_at(j).unwrap()
    let h = ch.hash64()
    match new_counts.get(h) {
      Some(occ) => new_counts[h] = { count: occ.count + 1, idx: j, }
      None => new_counts[h] = { count: 1, idx: j, }
    }
  }
  let candidates : Array[Anchor] = []
  for i in win.old_start..<win.old_end {
    let a = old_node.child_at(i).unwrap()
    let h = a.hash64()
    match (old_counts.get(h), new_counts.get(h)) {
      (Some(oa), Some(ob)) =>
        if oa.count == 1 && ob.count == 1 {
          let b = new_node.child_at(ob.idx).unwrap()
          if children_equal(a, b) {
            candidates.push({ old_idx: oa.idx, new_idx: ob.idx, })
          }
        }
      _ => ()
    }
  }
  let n = candidates.length()
  if n == 0 {
    return []
  }
  let tails : Array[Int32] = []
  let prev : Array[Int32] = Array::make(n, -1)
  for idx in 0..<n {
    let nj = candidates[idx].new_idx
    let mut lo = 0
    let mut hi = tails.length()
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      if candidates[tails[mid]].new_idx < nj {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      prev[idx] = tails[lo - 1]
    }
    if lo == tails.length() {
      tails.push(idx)
    } else {
      tails[lo] = idx
    }
  }
  let rev : Array[Anchor] = []
  let mut k = tails[tails.length() - 1]
  while k >= 0 {
    rev.push(candidates[k])
    k = prev[k]
  }
  let anchors : Array[Anchor] = Array(capacity=rev.length())
  let mut i = rev.length() - 1
  while i >= 0 {
    anchors.push(rev[i])
    i -= 1
  }
  anchors
}

///|
/// Exact `O(M * N)` LCS anchor fallback for small slices with duplicate items.
fn lcs_anchors_small(
  old_node : GreenNode,
  new_node : GreenNode,
  win : DiffWindow,
) -> Array[Anchor] {
  let m = win.old_end - win.old_start
  let n = win.new_end - win.new_start
  if m <= 0 || n <= 0 || m > 64 || n > 64 {
    return []
  }
  let stride = n + 1
  let dp : FixedArray[Int32] = FixedArray::make((m + 1) * stride, 0)
  let mut i = m - 1
  while i >= 0 {
    let a = old_node.child_at(win.old_start + i).unwrap()
    let mut j = n - 1
    while j >= 0 {
      let b = new_node.child_at(win.new_start + j).unwrap()
      if children_equal(a, b) {
        dp[i * stride + j] = dp[(i + 1) * stride + (j + 1)] + 1
      } else {
        let down = dp[(i + 1) * stride + j]
        let right = dp[i * stride + (j + 1)]
        dp[i * stride + j] = if down >= right { down } else { right }
      }
      j -= 1
    }
    i -= 1
  }
  let anchors : Array[Anchor] = []
  let mut i = 0
  let mut j = 0
  while i < m && j < n {
    let a = old_node.child_at(win.old_start + i).unwrap()
    let b = new_node.child_at(win.new_start + j).unwrap()
    if children_equal(a, b) {
      anchors.push({ old_idx: win.old_start + i, new_idx: win.new_start + j, })
      i += 1
      j += 1
    } else if dp[(i + 1) * stride + j] >= dp[i * stride + (j + 1)] {
      i += 1
    } else {
      j += 1
    }
  }
  anchors
}

///|
fn slice_range_in_old(
  old_node : GreenNode,
  start : Int32,
  end : Int32,
  base_offset : TextSize,
) -> TextRange {
  let old_len = old_node.children_count()
  let slice_start = if start < old_len {
    match old_node.child_at(start) {
      Some(ch) => base_offset + ch.rel_offset()
      None => base_offset + old_node.text_len()
    }
  } else {
    base_offset + old_node.text_len()
  }
  let slice_end = if end > start {
    match old_node.child_at(end - 1) {
      Some(ch) => base_offset + ch.rel_offset() + ch.text_len()
      None => slice_start
    }
  } else {
    slice_start
  }
  TextRange::new(slice_start, slice_end)
}

///|
fn children_slice_equals_text(
  node : GreenNode,
  start : Int32,
  end : Int32,
  expected : String,
) -> Bool {
  let buf = StringBuilder()
  append_children_text(node, start, end, buf)
  buf.to_string() == expected
}

///|
fn emit_leaf_gap(
  out : DiffBuffer,
  old_node : GreenNode,
  new_node : GreenNode,
  win : DiffWindow,
  base_offset : TextSize,
) -> Unit {
  let os = win.old_start
  let oe = win.old_end
  let ns = win.new_start
  let ne = win.new_end
  if os == oe && ns == ne {
    return
  }
  let old_span = oe - os
  let new_span = ne - ns
  if old_span == 1 && new_span == 1 {
    match (old_node.child_at(os), new_node.child_at(ns)) {
      (
        Some(GreenChild::Node(rel_offset=old_rel, node=a)),
        Some(GreenChild::Node(node=b, ..)),
      ) => {
        diff_green_nodes(out, a, b, base_offset + old_rel)
        return
      }
      _ => ()
    }
  }
  if old_span == new_span && old_span > 1 && old_span <= 16 {
    let mut all_matching_nodes = true
    for k in 0..<old_span {
      match (old_node.child_at(os + k), new_node.child_at(ns + k)) {
        (Some(GreenChild::Node(node=a, ..)), Some(GreenChild::Node(node=b, ..))) =>
          if a.kind() != b.kind() {
            all_matching_nodes = false
            break
          }
        _ => {
          all_matching_nodes = false
          break
        }
      }
    }
    if all_matching_nodes {
      for k in 0..<old_span {
        match (old_node.child_at(os + k), new_node.child_at(ns + k)) {
          (
            Some(GreenChild::Node(rel_offset=old_rel, node=a)),
            Some(GreenChild::Node(node=b, ..)),
          ) => diff_green_nodes(out, a, b, base_offset + old_rel)
          _ => ()
        }
      }
      return
    }
  }
  let range = slice_range_in_old(old_node, os, oe, base_offset)
  let buf = StringBuilder()
  append_children_text(new_node, ns, ne, buf)
  let replacement = buf.to_string()
  if range.is_empty() && replacement.is_empty() {
    return
  }
  if range.length().to_int() == replacement.length() &&
    children_slice_equals_text(old_node, os, oe, replacement) {
    return
  }
  out.push(range, replacement)
}

///|
fn emit_gap_diff(
  out : DiffBuffer,
  old_node : GreenNode,
  new_node : GreenNode,
  win : DiffWindow,
  base_offset : TextSize,
) -> Unit {
  let mut os = win.old_start
  let mut oe = win.old_end
  let mut ns = win.new_start
  let mut ne = win.new_end
  while os < oe && ns < ne {
    match (old_node.child_at(os), new_node.child_at(ns)) {
      (Some(a), Some(b)) =>
        if children_equal(a, b) {
          os += 1
          ns += 1
        } else {
          break
        }
      _ => break
    }
  }
  while os < oe && ns < ne {
    match (old_node.child_at(oe - 1), new_node.child_at(ne - 1)) {
      (Some(a), Some(b)) =>
        if children_equal(a, b) {
          oe -= 1
          ne -= 1
        } else {
          break
        }
      _ => break
    }
  }
  if os == oe && ns == ne {
    return
  }
  let trimmed : DiffWindow = {
    old_start: os,
    old_end: oe,
    new_start: ns,
    new_end: ne,
  }
  if oe - os > 1 && ne - ns > 1 {
    let anchors = patience_anchors(old_node, new_node, trimmed)
    if !anchors.is_empty() {
      let mut cur_o = os
      let mut cur_n = ns
      for anchor in anchors {
        emit_gap_diff(
          out,
          old_node,
          new_node,
          {
            old_start: cur_o,
            old_end: anchor.old_idx,
            new_start: cur_n,
            new_end: anchor.new_idx,
          },
          base_offset,
        )
        cur_o = anchor.old_idx + 1
        cur_n = anchor.new_idx + 1
      }
      emit_gap_diff(
        out,
        old_node,
        new_node,
        { old_start: cur_o, old_end: oe, new_start: cur_n, new_end: ne, },
        base_offset,
      )
      return
    }
    if oe - os <= 64 && ne - ns <= 64 {
      let lcs = lcs_anchors_small(old_node, new_node, trimmed)
      if !lcs.is_empty() {
        let mut cur_o = os
        let mut cur_n = ns
        for anchor in lcs {
          emit_leaf_gap(
            out,
            old_node,
            new_node,
            {
              old_start: cur_o,
              old_end: anchor.old_idx,
              new_start: cur_n,
              new_end: anchor.new_idx,
            },
            base_offset,
          )
          cur_o = anchor.old_idx + 1
          cur_n = anchor.new_idx + 1
        }
        emit_leaf_gap(
          out,
          old_node,
          new_node,
          { old_start: cur_o, old_end: oe, new_start: cur_n, new_end: ne, },
          base_offset,
        )
        return
      }
    }
  }
  emit_leaf_gap(out, old_node, new_node, trimmed, base_offset)
}

///|
fn diff_green_nodes(
  out : DiffBuffer,
  old_node : GreenNode,
  new_node : GreenNode,
  base_offset : TextSize,
) -> Unit {
  if physical_equal(old_node, new_node) || old_node == new_node {
    return
  }
  emit_gap_diff(
    out,
    old_node,
    new_node,
    {
      old_start: 0,
      old_end: old_node.children_count(),
      new_start: 0,
      new_end: new_node.children_count(),
    },
    base_offset,
  )
}

///|
/// Computes minimal non-overlapping multi-hunk `TextEdit`s transforming
/// `old_root` into `new_root`, skipping identical subtrees in `O(1)` and
/// aligning changed child sequences via Patience/LCS anchors.
///
/// Guarantees `apply_edits(old_root.text(), diff_trees(old_root, new_root)) == new_root.text()`.
pub fn diff_trees(
  old_root : GreenNode,
  new_root : GreenNode,
) -> Array[TextEdit] {
  let out = DiffBuffer::new(old_root)
  diff_green_nodes(out, old_root, new_root, TextSize::zero())
  out.flush()
  out.edits
}
