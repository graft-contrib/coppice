///|
#derive(Debug)
struct ArbTree {
  green : @coppice.GreenNode
  expected : String
  ops : Array[Int32]
}

///|
fn emit_tok(
  b : @coppice.GreenNodeBuilder,
  buf : StringBuilder,
  kind : @coppice.SyntaxKind,
  text : String,
) -> Unit {
  b.token(kind, text)
  buf.write_string(text)
}

///|
fn build_tree_from_ops(ops : Array[Int32]) -> (@coppice.GreenNode, String) {
  let words : FixedArray[String] = [
    "a", "foo", "42", " ", "\n", "\r\n", "\r", "", "日本語", "😀", "()",
  ]
  let root_kind = @coppice.SyntaxKind::new(0)
  let group_kind = @coppice.SyntaxKind::new(1)
  let tok_kind = @coppice.SyntaxKind::new(2)
  let empty_kind = @coppice.SyntaxKind::new(3)
  let buf = StringBuilder()
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(root_kind)
  let mut open_depth = 0
  for i in 0..<ops.length() {
    let roll = ops[i].abs() % 12
    if roll < 3 && open_depth < 4 {
      b.start_node(group_kind)
      open_depth += 1
    } else if roll == 3 && open_depth > 0 {
      b.finish_node()
      open_depth -= 1
    } else if roll == 4 {
      b.start_node(empty_kind)
      b.finish_node()
    } else if roll == 5 && i > 0 {
      let cp = b.checkpoint()
      let w = words[ops[i].abs() % words.length()]
      emit_tok(b, buf, tok_kind, w)
      b.start_node_at(cp, group_kind)
      b.finish_node()
      continue
    } else {
      let w = words[ops[i].abs() % words.length()]
      emit_tok(b, buf, tok_kind, w)
    }
  }
  while open_depth > 0 {
    b.finish_node()
    open_depth -= 1
  }
  b.finish_node()
  (b.finish(), buf.to_string())
}

///|
impl @quickcheck.Arbitrary for ArbTree with fn arbitrary(size, rs) {
  let count = if size <= 0 { 0 } else { rs.next_int().abs() % 24 + 1 }
  let ops : Array[Int32] = Array(capacity=count)
  for _ in 0..<count {
    ops.push(rs.next_int().abs() % 96)
  }
  let (green, expected) = build_tree_from_ops(ops)
  { green, expected, ops, }
}

///|
impl @shrink.Shrink for ArbTree with fn shrink(self) {
  let out : Array[ArbTree] = []
  let len = self.ops.length()
  if len > 0 {
    let half = len / 2
    let first : Array[Int32] = []
    for i in 0..<half {
      first.push(self.ops[i])
    }
    let (g1, e1) = build_tree_from_ops(first)
    out.push({ green: g1, expected: e1, ops: first, })
    if len > 1 {
      let drop_last : Array[Int32] = []
      for i in 0..<(len - 1) {
        drop_last.push(self.ops[i])
      }
      let (g2, e2) = build_tree_from_ops(drop_last)
      out.push({ green: g2, expected: e2, ops: drop_last, })
    }
  }
  out.iter()
}

///|
#derive(Debug)
struct ArbTreePair {
  a : ArbTree
  b : ArbTree
}

///|
impl @quickcheck.Arbitrary for ArbTreePair with fn arbitrary(size, rs) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, rs),
    b: @quickcheck.Arbitrary::arbitrary(size, rs),
  }
}

///|
impl @shrink.Shrink for ArbTreePair with fn shrink(self) {
  let out : Array[ArbTreePair] = []
  for sa in @shrink.Shrink::shrink(self.a) {
    out.push({ a: sa, b: self.b, })
  }
  for sb in @shrink.Shrink::shrink(self.b) {
    out.push({ a: self.a, b: sb, })
  }
  out.iter()
}

///|
fn collect_all_tokens(
  root : @coppice.SyntaxNode,
) -> Array[@coppice.SyntaxToken] {
  let out : Array[@coppice.SyntaxToken] = []
  for el in root.descendants_with_tokens() {
    match el {
      @coppice.SyntaxElement::Token(t) => out.push(t)
      @coppice.SyntaxElement::Node(_) => ()
    }
  }
  out
}

///|
test "pbt: lossless round-trip, leaf scans, token_at_offset, pointers, and line index" {
  @quickcheck.check(count=150, (t : ArbTree) => {
    let root = @coppice.SyntaxNode::new_root(t.green)
    if root.text() != t.expected {
      return false
    }
    if root.text_len().to_int() != t.expected.length() {
      return false
    }
    let all_toks = collect_all_tokens(root)
    if all_toks.is_empty() {
      if root.first_leaf_token() is Some(_) || root.last_leaf_token() is Some(_) {
        return false
      }
    } else {
      if root.first_leaf_token() != Some(all_toks[0]) {
        return false
      }
      if root.last_leaf_token() != Some(all_toks[all_toks.length() - 1]) {
        return false
      }
    }
    let total = root.text_len().to_int()
    for off in 0..<=total {
      let ts = @coppice.TextSize::from_int(off)
      match root.token_at_offset(ts) {
        @coppice.TokenAtOffset::None => if total > 0 { return false }
        @coppice.TokenAtOffset::Single(tok) =>
          if !tok.text_range().contains_inclusive(ts) {
            return false
          }
        @coppice.TokenAtOffset::Between(l, r) =>
          if l.text_range().end() != ts || r.text_range().start() != ts {
            return false
          }
      }
    }
    for node in root.descendants() {
      let ptr = @coppice.SyntaxNodePtr::new(node)
      match ptr.to_node(root) {
        Some(resolved) =>
          if resolved.kind() != node.kind() ||
            resolved.text_range() != node.text_range() {
            return false
          }
        None => return false
      }
    }
    let li = @coppice.LineIndex::new(t.expected)
    for off in 0..<=total {
      let ts = @coppice.TextSize::from_int(off)
      let is_mid_crlf = off > 0 &&
        off < total &&
        t.expected.code_unit_at(off - 1) == 0x000D &&
        t.expected.code_unit_at(off) == 0x000A
      let want_off = if is_mid_crlf {
        @coppice.TextSize::from_int(off - 1)
      } else {
        ts
      }
      let lc16 = li.line_col(ts)
      if li.offset(lc16) != Some(want_off) {
        return false
      }
      if off > 0 && off < total {
        let prev = t.expected.code_unit_at(off - 1)
        let curr = t.expected.code_unit_at(off)
        if prev >= 0xD800 && prev <= 0xDBFF && curr >= 0xDC00 && curr <= 0xDFFF {
          continue
        }
      }
      let lc8 = li.line_col_utf8(ts, t.expected)
      if li.offset_from_utf8(lc8, t.expected) != Some(want_off) {
        return false
      }
      let lc32 = li.line_col_utf32(ts, t.expected)
      if li.offset_from_utf32(lc32, t.expected) != Some(want_off) {
        return false
      }
    }
    if total > 0 {
      let mid = @coppice.TextSize::from_int(total / 2)
      let tok_opt = match root.token_at_offset(mid) {
        @coppice.TokenAtOffset::Single(tok) => Some(tok)
        @coppice.TokenAtOffset::Between(l, _) => Some(l)
        @coppice.TokenAtOffset::None => None
      }
      match tok_opt {
        Some(tok) => {
          let r = tok.text_range()
          let repl = "REPLACEMENT"
          let new_green = tok.replace_with(
            @coppice.GreenToken::new(tok.kind(), repl),
          )
          let want = t.expected[0:r.start().to_int()].to_owned() +
            repl +
            t.expected[r.end().to_int():total].to_owned()
          if new_green.text() != want {
            return false
          }
          if t.green.text() != t.expected {
            return false
          }
        }
        None => return false
      }
    }
    true
  })
}

///|
test "pbt: SyntaxEditor batch edits match equivalent TextEdits and preserve immutability" {
  @quickcheck.check(count=120, (t : ArbTree) => {
    let root = @coppice.SyntaxNode::new_root(t.green)
    let toks = collect_all_tokens(root)
    if toks.is_empty() {
      return true
    }
    let ed = @coppice.SyntaxEditor::new(root)
    let text_edits : Array[@coppice.TextEdit] = []
    let tok_kind = @coppice.SyntaxKind::new(2)
    let mut last_end = -1
    for i in 0..<toks.length() {
      if i % 3 != 0 {
        continue
      }
      let tok = toks[i]
      let r = tok.text_range()
      if r.start().to_int() < last_end {
        continue
      }
      // Skip adjacent empty tokens so TextEdit ranges stay strictly non-overlapping.
      if r.is_empty() && r.start().to_int() == last_end {
        continue
      }
      last_end = r.end().to_int()
      match i % 9 {
        0 => {
          let repl = "R\{i}"
          ed.replace(
            tok.to_element(),
            @coppice.GreenElement::Token(
              @coppice.GreenToken::new(tok_kind, repl),
            ),
          )
          text_edits.push(@coppice.TextEdit::new(r, repl))
        }
        3 => {
          ed.delete(tok.to_element())
          text_edits.push(@coppice.TextEdit::delete(r))
        }
        _ => {
          let ins = "I\{i}"
          ed.insert_before(tok.to_element(), [
            @coppice.GreenElement::Token(
              @coppice.GreenToken::new(tok_kind, ins),
            ),
          ])
          text_edits.push(@coppice.TextEdit::insert(r.start(), ins))
        }
      }
    }
    let edited = ed.finish() catch { _ => return false }
    let want = @coppice.apply_edits(t.expected, text_edits) catch {
      _ => return false
    }
    edited.text() == want && t.green.text() == t.expected
  })
}

///|
test "pbt: apply_edits(diff_trees(a, b)) always reproduces b.text()" {
  @quickcheck.check(count=120, (pair : ArbTreePair) => {
    let edits = @coppice.diff_trees(pair.a.green, pair.b.green)
    let applied = @coppice.apply_edits(pair.a.expected, edits) catch {
      _ => return false
    }
    applied == pair.b.expected
  })
}

///|
test "pbt: SyntaxNodePtr rejects mismatched snapshots and ReuseCursor enforces lookahead guard" {
  @quickcheck.check(count=120, (pair : ArbTreePair) => {
    let root_a = @coppice.SyntaxNode::new_root(pair.a.green)
    let root_b = @coppice.SyntaxNode::new_root(pair.b.green)
    if pair.a.green.hash64() != pair.b.green.hash64() {
      for node in root_a.descendants() {
        let ptr = @coppice.SyntaxNodePtr::new(node)
        if ptr.to_node(root_b) is Some(_) {
          return false
        }
      }
    }
    let edits = @coppice.diff_trees(pair.a.green, pair.b.green)
    let new_text = @coppice.apply_edits(pair.a.expected, edits) catch {
      _ => return false
    }
    let rc = @coppice.ReuseCursor::new(pair.a.green, edits) catch {
      _ => return false
    }
    let new_len = new_text.length()
    let lookaheads : FixedArray[Int32] = [0, 1, 3, 7]
    for la in lookaheads {
      let la_ts = @coppice.TextSize::from_int(la)
      for off in 0..<new_len {
        let off_ts = @coppice.TextSize::from_int(off)
        match rc.try_reuse_any(off_ts, lookahead_len=la_ts) {
          None => ()
          Some(reused) => {
            let rlen = reused.text_len().to_int()
            if off + rlen > new_len {
              return false
            }
            if new_text[off:off + rlen].to_owned() != reused.text() {
              return false
            }
            match rc.old_offset_of(off_ts) {
              None => return false
              Some(old_start_ts) => {
                let old_s = old_start_ts.to_int().to_int64()
                let old_e = old_s + rlen.to_int64() + la.to_int64()
                for e in edits {
                  let es = e.range.start().to_int().to_int64()
                  let ee = e.range.end().to_int().to_int64()
                  if !(old_e < es || old_s > ee) {
                    return false
                  }
                }
              }
            }
          }
        }
      }
    }
    true
  })
}
