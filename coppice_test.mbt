///|
let k_root : @coppice.SyntaxKind = @coppice.SyntaxKind::new(0)

///|
let k_list : @coppice.SyntaxKind = @coppice.SyntaxKind::new(1)

///|
let k_ident : @coppice.SyntaxKind = @coppice.SyntaxKind::new(2)

///|
let k_num : @coppice.SyntaxKind = @coppice.SyntaxKind::new(3)

///|
let k_ws : @coppice.SyntaxKind = @coppice.SyntaxKind::new(4)

///|
let k_lparen : @coppice.SyntaxKind = @coppice.SyntaxKind::new(5)

///|
let k_rparen : @coppice.SyntaxKind = @coppice.SyntaxKind::new(6)

///|
let k_bin : @coppice.SyntaxKind = @coppice.SyntaxKind::new(7)

///|
let k_plus : @coppice.SyntaxKind = @coppice.SyntaxKind::new(8)

///|
let k_wrap : @coppice.SyntaxKind = @coppice.SyntaxKind::new(9)

///|
let k_empty : @coppice.SyntaxKind = @coppice.SyntaxKind::new(10)

///|
fn kind_name(k : @coppice.SyntaxKind) -> String {
  match k.raw() {
    0 => "ROOT"
    1 => "LIST"
    2 => "IDENT"
    3 => "NUM"
    4 => "WS"
    5 => "LPAREN"
    6 => "RPAREN"
    7 => "BIN"
    8 => "PLUS"
    9 => "WRAP"
    10 => "EMPTY"
    _ => "UNKNOWN"
  }
}

///|
fn[T] expect_err(
  f : () -> T raise @coppice.CoppiceError,
) -> @coppice.CoppiceError? {
  try {
    let _ = f()
    None
  } catch {
    e => Some(e)
  }
}

///|
struct ListAst {
  syntax : @coppice.SyntaxNode
}

///|
impl @coppice.AstNode for ListAst with fn can_cast(kind) {
  kind == k_list
}

///|
impl @coppice.AstNode for ListAst with fn cast(node) {
  if node.kind() == k_list {
    Some({ syntax: node, })
  } else {
    None
  }
}

///|
impl @coppice.AstNode for ListAst with fn syntax(self) {
  self.syntax
}

///|
fn build_node(
  b : @coppice.GreenNodeBuilder,
  kind : @coppice.SyntaxKind,
  body : () -> Unit,
) -> Unit {
  b.start_node(kind)
  body()
  b.finish_node()
}

///|
test "basic green builder and red node span inspection" {
  let b = @coppice.GreenNodeBuilder::new()
  build_node(b, k_root, () => {
    build_node(b, k_list, () => {
      b.token(k_lparen, "(")
      b.token(k_ident, "coppice")
      b.token(k_rparen, ")")
    })
  })
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let list = root.first_child_of_kind(k_list).unwrap()
  assert_eq(list.kind(), k_list)
  assert_eq(list.text_range().length().to_int(), 9)
  assert_eq(list.text(), "(coppice)")
}

///|
test "text size, range, checked arithmetic, and multi-encoding line index" {
  let s = "hello\nworld\r\n日本語\r😀end"
  let idx = @coppice.LineIndex::new(s)
  assert_false(idx.is_ascii_only())
  assert_eq(idx.line_count(), 4)
  assert_eq(idx.text_len(), s.length())
  assert_eq(
    idx.line_col(@coppice.TextSize::from_int(0)),
    @coppice.LineCol::new(0, 0),
  )
  assert_eq(
    idx.line_col(@coppice.TextSize::from_int(6)),
    @coppice.LineCol::new(1, 0),
  )
  assert_eq(
    idx.line_col(@coppice.TextSize::from_int(13)),
    @coppice.LineCol::new(2, 0),
  )
  // Emoji is 2 UTF-16 code units; "end" starts at offset 17 + 2 = 19.
  assert_eq(
    idx.line_col(@coppice.TextSize::from_int(19)),
    @coppice.LineCol::new(3, 2),
  )
  assert_eq(
    idx.offset(@coppice.LineCol::new(3, 2)),
    Some(@coppice.TextSize::from_int(19)),
  )
  assert_eq(idx.offset(@coppice.LineCol::new(4, 0)), None)

  // UTF-8: 😀 is 4 bytes, so "end" is at byte col 4.
  assert_eq(
    idx.line_col_utf8(@coppice.TextSize::from_int(19), s),
    @coppice.LineCol::new(3, 4),
  )
  assert_eq(
    idx.offset_from_utf8(@coppice.LineCol::new(3, 4), s),
    Some(@coppice.TextSize::from_int(19)),
  )
  // UTF-32: 😀 is 1 scalar, so "end" is at col 1.
  assert_eq(
    idx.line_col_utf32(@coppice.TextSize::from_int(19), s),
    @coppice.LineCol::new(3, 1),
  )
  assert_eq(
    idx.offset_from_utf32(@coppice.LineCol::new(3, 1), s),
    Some(@coppice.TextSize::from_int(19)),
  )
  // Trimmed line range excludes \r\n.
  let lr1 = idx.line_range_trimmed(1).unwrap()
  assert_eq(lr1.slice(s).to_owned(), "world")
  let lr1_full = idx.line_range(1).unwrap()
  assert_eq(lr1_full.slice(s).to_owned(), "world\r\n")

  // ASCII fast path.
  let ascii = "abc\ndef"
  let aidx = @coppice.LineIndex::new(ascii)
  assert_true(aidx.is_ascii_only())
  assert_eq(
    aidx.line_col_utf8(@coppice.TextSize::from_int(5), ascii),
    @coppice.LineCol::new(1, 1),
  )
  assert_eq(
    aidx.line_col_utf32(@coppice.TextSize::from_int(5), ascii),
    @coppice.LineCol::new(1, 1),
  )

  // Checked arithmetic & range helpers.
  assert_eq(@coppice.TextSize::checked_from_int(-1), None)
  assert_eq(
    @coppice.TextSize::from_int(2147483647).checked_add(
      @coppice.TextSize::from_int(1),
    ),
    None,
  )
  assert_eq(
    @coppice.TextSize::from_int(2).checked_sub(@coppice.TextSize::from_int(5)),
    None,
  )
  let r1 = @coppice.TextRange::new(
    @coppice.TextSize::from_int(6),
    @coppice.TextSize::from_int(11),
  )
  assert_eq(r1.slice(s).to_owned(), "world")
  let r2 = @coppice.TextRange::new(
    @coppice.TextSize::from_int(9),
    @coppice.TextSize::from_int(16),
  )
  assert_true(r1.overlaps(r2))
  assert_eq(
    r1.intersect(r2),
    Some(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(9),
        @coppice.TextSize::from_int(11),
      ),
    ),
  )
  assert_eq(
    r1.cover(r2),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(6),
      @coppice.TextSize::from_int(16),
    ),
  )
  assert_eq(
    r1.subtract(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(8),
        @coppice.TextSize::from_int(10),
      ),
    ),
    Some(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(2),
        @coppice.TextSize::from_int(4),
      ),
    ),
  )
}

///|
test "checkpoint and nested start_node_at match expected nesting and Pratt semantics" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  let cp = b.checkpoint()
  b.token(k_num, "1")
  b.token(k_ws, " ")
  b.token(k_plus, "+")
  b.token(k_ws, " ")
  b.token(k_num, "2")
  // Outer wrapper first, inner wrapper second: inner must be nested inside outer.
  b.start_node_at(cp, k_wrap)
  b.start_node_at(cp, k_bin)
  b.finish_node() // finishes BIN
  b.finish_node() // finishes WRAP
  b.token(k_ws, "!")
  b.finish_node() // finishes ROOT
  let root = @coppice.SyntaxNode::new_root(b.finish())
  assert_eq(root.text(), "1 + 2!")
  assert_eq(root.text_len(), @coppice.TextSize::from_int(6))
  let wrap = root.first_child().unwrap()
  assert_eq(wrap.kind(), k_wrap)
  assert_eq(wrap.text(), "1 + 2")
  assert_eq(
    wrap.text_range(),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(0),
      @coppice.TextSize::from_int(5),
    ),
  )
  let bin = wrap.first_child().unwrap()
  assert_eq(bin.kind(), k_bin)
  assert_eq(bin.text(), "1 + 2")
  assert_eq(bin.depth(), 2)
  assert_eq(bin.root(), root)
  let bang = wrap.next_sibling_or_token().unwrap()
  assert_eq(bang.text(), "!")
  assert_eq(
    bang.text_range(),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(5),
      @coppice.TextSize::from_int(6),
    ),
  )

  // Left-recursive and right-recursive Pratt checkpoint patterns remain valid.
  let bp = @coppice.GreenNodeBuilder::new()
  bp.start_node(k_root)
  let cp_outer = bp.checkpoint()
  bp.token(k_num, "1")
  bp.token(k_plus, "+")
  bp.token(k_num, "2")
  bp.start_node_at(cp_outer, k_bin)
  bp.finish_node()
  bp.token(k_plus, "+")
  let cp_rhs = bp.checkpoint()
  bp.token(k_num, "3")
  bp.token(k_plus, "*")
  bp.token(k_num, "4")
  bp.start_node_at(cp_rhs, k_wrap)
  bp.finish_node()
  bp.start_node_at(cp_outer, k_bin)
  bp.finish_node()
  bp.finish_node()
  let pratt = @coppice.SyntaxNode::new_root(bp.finish())
  assert_eq(pratt.text(), "1+2+3*4")
  let top_bin = pratt.first_child().unwrap()
  assert_eq(top_bin.kind(), k_bin)
  assert_eq(top_bin.first_child().unwrap().text(), "1+2")
  assert_eq(top_bin.last_child().unwrap().text(), "3*4")

  // start_node_at wraps outside an open inner start_node even when 0 tokens preceded it,
  // and inner checkpoints stay valid after the outer wrap shifts the inner frame.
  let bs = @coppice.GreenNodeBuilder::new()
  bs.start_node(k_root)
  let cp_outer_s = bs.checkpoint()
  bs.start_node(k_list)
  let cp_inner_s = bs.checkpoint()
  bs.token(k_ident, "x")
  bs.start_node_at(cp_outer_s, k_wrap)
  bs.start_node_at(cp_inner_s, k_bin)
  bs.finish_node() // finishes BIN
  bs.finish_node() // finishes LIST
  bs.finish_node() // finishes WRAP
  bs.finish_node() // finishes ROOT
  let nested = @coppice.SyntaxNode::new_root(bs.finish())
  let n_wrap = nested.first_child().unwrap()
  assert_eq(n_wrap.kind(), k_wrap)
  let n_list = n_wrap.first_child().unwrap()
  assert_eq(n_list.kind(), k_list)
  let n_bin = n_list.first_child().unwrap()
  assert_eq(n_bin.kind(), k_bin)
  assert_eq(n_bin.text(), "x")

  // Outer start_node_at wraps outside both an open inner start_node and its inner start_node_at.
  let bs2 = @coppice.GreenNodeBuilder::new()
  bs2.start_node(k_root)
  let cp_top = bs2.checkpoint()
  bs2.start_node(k_list)
  let cp_in = bs2.checkpoint()
  bs2.token(k_ident, "y")
  bs2.start_node_at(cp_in, k_bin)
  bs2.start_node_at(cp_top, k_wrap)
  bs2.finish_node() // finishes BIN
  bs2.finish_node() // finishes LIST
  bs2.finish_node() // finishes WRAP
  bs2.finish_node() // finishes ROOT
  let nested2 = @coppice.SyntaxNode::new_root(bs2.finish())
  let w2 = nested2.first_child().unwrap()
  assert_eq(w2.kind(), k_wrap)
  let l2 = w2.first_child().unwrap()
  assert_eq(l2.kind(), k_list)
  let b2 = l2.first_child().unwrap()
  assert_eq(b2.kind(), k_bin)
  assert_eq(b2.text(), "y")
}

///|
test "NodeCache interns tokens/nodes and enforces bounded generational eviction" {
  let cache = @coppice.NodeCache::new()
  let b = @coppice.GreenNodeBuilder::with_cache(cache)
  b.start_node(k_root)
  for i in 0..<3 {
    if i > 0 {
      b.token(k_ws, " ")
    }
    b.start_node(k_list)
    b.token(k_lparen, "(")
    b.token(k_ident, "x")
    b.token(k_rparen, ")")
    b.finish_node()
  }
  b.finish_node()
  let (green, cache2) = b.finish_with_cache()
  assert_eq(green.text(), "(x) (x) (x)")
  let stats = cache2.stats()
  assert_eq(stats.node_hits, 2)
  assert_eq(stats.node_misses, 2) // 1 LIST + 1 ROOT
  assert_eq(cache2.node_count(), 2)
  assert_true(stats.token_hits >= 6)

  // Bounded generational cache promotes hot nodes and evicts cold ones.
  let small = @coppice.NodeCache::new(max_nodes=2, max_tokens=2)
  let hot = small.node(k_list, [
    @coppice.GreenElement::Token(small.token(k_ident, "hot")),
  ])
  let _ = small.node(k_list, [
    @coppice.GreenElement::Token(small.token(k_ident, "cold1")),
  ])
  // Next insert rotates generation 0 -> prev.
  let _ = small.node(k_list, [
    @coppice.GreenElement::Token(small.token(k_ident, "cold2")),
  ])
  // Touching `hot` promotes it from prev into current generation.
  let hot2 = small.node(k_list, [
    @coppice.GreenElement::Token(small.token(k_ident, "hot")),
  ])
  assert_true(physical_equal(hot, hot2))
  // Insert enough cold nodes to rotate again and evict `cold1`.
  let _ = small.node(k_list, [
    @coppice.GreenElement::Token(small.token(k_ident, "cold3")),
  ])
  let _ = small.node(k_list, [
    @coppice.GreenElement::Token(small.token(k_ident, "cold4")),
  ])
  assert_true(small.stats().evictions > 0)
}

///|
test "empty interior nodes do not break first_leaf_token, last_leaf_token, or token_at_offset" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_empty)
  b.finish_node()
  b.start_node(k_wrap)
  b.start_node(k_empty)
  b.finish_node()
  b.finish_node()
  b.token(k_ident, "alpha")
  b.start_node(k_empty)
  b.finish_node()
  b.token(k_num, "42")
  b.start_node(k_empty)
  b.finish_node()
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  assert_eq(root.text(), "alpha42")
  assert_eq(root.first_leaf_token().unwrap().text(), "alpha")
  assert_eq(root.last_leaf_token().unwrap().text(), "42")
  match root.token_at_offset(@coppice.TextSize::from_int(5)) {
    @coppice.TokenAtOffset::Between(l, r) => {
      assert_eq(l.text(), "alpha")
      assert_eq(r.text(), "42")
    }
    other => fail("expected Between(alpha, 42), got \{Debug::to_repr(other)}")
  }
  // Empty range on boundary shared by adjacent children stops covering_element at parent.
  let cov = root.covering_element(
    @coppice.TextRange::empty(@coppice.TextSize::from_int(5)),
  )
  assert_eq(cov.kind(), k_root)
  // Empty range at 0 is shared by leading empty nodes and "alpha" -> stops at root.
  let cov_start = root.covering_element(
    @coppice.TextRange::empty(@coppice.TextSize::from_int(0)),
  )
  assert_eq(cov_start.kind(), k_root)
  // Empty range strictly inside "alpha" descends into token "alpha".
  let cov_mid = root.covering_element(
    @coppice.TextRange::empty(@coppice.TextSize::from_int(2)),
  )
  assert_eq(cov_mid.kind(), k_ident)
  assert_eq(cov_mid.text(), "alpha")
}

///|
test "red tree navigation, preorder_with_tokens, siblings, pointers, and AstPtr" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_list)
  b.token(k_lparen, "(")
  b.token(k_ident, "add")
  b.token(k_ws, " ")
  b.token(k_num, "12")
  b.token(k_rparen, ")")
  b.finish_node()
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  assert_eq(root.text(), "(add 12)")

  let list = root.first_child_of_kind(k_list).unwrap()
  assert_eq(list.first_token_of_kind(k_ident).unwrap().text(), "add")
  assert_eq(list.last_token().unwrap().text(), ")")
  assert_eq(list.ancestors().count(), 2)
  assert_eq(root.descendants().count(), 2)
  assert_eq(root.preorder().count(), 4)
  // 2 nodes + 5 tokens = 7 elements -> 14 enter/leave events.
  assert_eq(root.preorder_with_tokens().count(), 14)
  assert_eq(root.descendants_with_tokens().count(), 7)
  assert_eq(list.siblings(@coppice.Direction::Next).count(), 1)
  assert_eq(list.siblings_with_tokens(@coppice.Direction::Prev).count(), 1)

  // SyntaxNode usable as Map key via Hash + Eq.
  let visited : Map[@coppice.SyntaxNode, Int32] = Map([])
  visited[root] = 1
  visited[list] = 2
  assert_eq(visited.get(root), Some(1))
  assert_eq(visited.get(list), Some(2))

  // Lightweight SyntaxNodePtr & typed AstPtr roundtrip.
  let ptr = @coppice.SyntaxNodePtr::new(list)
  assert_eq(ptr.to_node(root), Some(list))
  let list_ast = (@coppice.AstNode::cast(list) : ListAst?).unwrap()
  let ast_ptr = @coppice.AstPtr::new(list_ast)
  assert_eq(@coppice.AstNode::syntax(ast_ptr.to_node(root).unwrap()), list)

  // Out-of-bounds covering_element returns root instead of clamping to child 0.
  let cov_oob = root.covering_element(
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(10),
      @coppice.TextSize::from_int(12),
    ),
  )
  assert_eq(cov_oob.kind(), k_root)
  assert_eq(
    root.covering_node(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(1),
        @coppice.TextSize::from_int(7),
      ),
    ),
    list,
  )

  let dump = root.debug_dump(kind_name)
  assert_true(dump.contains("ROOT@0..8"))
  assert_true(dump.contains("IDENT@1..4"))
}

///|
test "incremental reuse_node and diff_trees/apply_edits" {
  let cache = @coppice.NodeCache::new()
  let b0 = @coppice.GreenNodeBuilder::with_cache(cache)
  b0.start_node(k_root)
  b0.start_node(k_list)
  b0.token(k_lparen, "(")
  b0.token(k_ident, "foo")
  b0.token(k_ws, " ")
  b0.token(k_num, "42")
  b0.token(k_rparen, ")")
  b0.finish_node()
  b0.start_node(k_list)
  b0.token(k_lparen, "(")
  b0.token(k_ident, "bar")
  b0.token(k_ws, " ")
  b0.token(k_num, "99")
  b0.token(k_rparen, ")")
  b0.finish_node()
  b0.finish_node()
  let (green0, cache2) = b0.finish_with_cache()
  let first_list = green0.child_at(0).unwrap().as_node().unwrap()

  // Reuse first_list verbatim while replacing second list.
  let b1 = @coppice.GreenNodeBuilder::with_cache(cache2)
  b1.start_node(k_root)
  b1.reuse_node(first_list)
  b1.start_node(k_list)
  b1.token(k_lparen, "(")
  b1.token(k_ident, "baz")
  b1.token(k_ws, " ")
  b1.token(k_num, "7")
  b1.token(k_rparen, ")")
  b1.finish_node()
  b1.finish_node()
  let green1 = b1.finish()
  assert_true(
    physical_equal(
      green0.child_at(0).unwrap().as_node().unwrap(),
      green1.child_at(0).unwrap().as_node().unwrap(),
    ),
  )
  let edits = @coppice.diff_trees(green0, green1)
  assert_eq(@coppice.apply_edits(green0.text(), edits), green1.text())
  // LCS aligns the unchanged space token, producing 2 surgical edits ("bar"->"baz", "99"->"7").
  assert_eq(edits.length(), 2)
  assert_eq(edits[0].replacement, "baz")
  assert_eq(edits[1].replacement, "7")

  // Overlapping edits rejected.
  let ov_err = expect_err(() => {
    @coppice.apply_edits("abcdef", [
      @coppice.TextEdit::new(
        @coppice.TextRange::new(
          @coppice.TextSize::from_int(1),
          @coppice.TextSize::from_int(4),
        ),
        "X",
      ),
      @coppice.TextEdit::new(
        @coppice.TextRange::new(
          @coppice.TextSize::from_int(3),
          @coppice.TextSize::from_int(5),
        ),
        "Y",
      ),
    ])
  })
  assert_true(ov_err is Some(@coppice.OverlappingEdits(_, _)))
}

///|
test "SyntaxNodePtr and AstPtr validate root snapshot hash and fail closed on mutated trees" {
  let build_two_lists = (first : String, second : String) => {
    let b = @coppice.GreenNodeBuilder::new()
    b.start_node(k_root)
    b.start_node(k_list)
    b.token(k_lparen, "(")
    b.token(k_ident, first)
    b.token(k_rparen, ")")
    b.finish_node()
    b.token(k_ws, " ")
    b.start_node(k_list)
    b.token(k_lparen, "(")
    b.token(k_ident, second)
    b.token(k_rparen, ")")
    b.finish_node()
    b.finish_node()
    @coppice.SyntaxNode::new_root(b.finish())
  }
  let root1 = build_two_lists("foo", "bar")
  let list1 = root1.first_child_of_kind(k_list).unwrap()
  let ptr = @coppice.SyntaxNodePtr::new(list1)
  let ast_ptr = @coppice.AstPtr::new(
    (@coppice.AstNode::cast(list1) : ListAst?).unwrap(),
  )
  assert_eq(ptr.root_hash(), root1.green().hash64())
  assert_eq(ptr.to_node(root1), Some(list1))
  assert_eq(@coppice.AstNode::syntax(ast_ptr.to_node(root1).unwrap()), list1)
  let root_clone = build_two_lists("foo", "bar")
  assert_eq(ptr.to_node(root_clone).unwrap().text(), "(foo)")

  // Same-length in-place mutation of the target node fails closed (None).
  let root_mut_same = build_two_lists("baz", "bar")
  assert_true(ptr.to_node(root_mut_same) is None)
  assert_true(ast_ptr.to_node(root_mut_same) is None)

  // Mutating an unrelated sibling also fails closed because root snapshot hash changed.
  let root_mut_sibling = build_two_lists("foo", "qux")
  assert_true(ptr.to_node(root_mut_sibling) is None)
  assert_true(ast_ptr.to_node(root_mut_sibling) is None)

  // Explicit from_parts with matching vs mismatched root_hash.
  let ok_parts = @coppice.SyntaxNodePtr::from_parts(
    k_list,
    list1.text_range(),
    root1.green().hash64(),
  )
  assert_eq(ok_parts.to_node(root1), Some(list1))
  let bad_parts = @coppice.SyntaxNodePtr::from_parts(
    k_list,
    list1.text_range(),
    root1.green().hash64() ^ 1UL,
  )
  assert_true(bad_parts.to_node(root1) is None)
}

///|
test "ReuseCursor lookahead margin, high-water mark, nested fallback, and safe_reuse_end" {
  // Tree: "[WRAP [LIST alpha] [WS ' '] [LIST beta]] [WS ' '] [LIST gamma]"
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_wrap)
  b.start_node(k_list)
  b.token(k_ident, "alpha")
  b.finish_node()
  b.token(k_ws, " ")
  b.start_node(k_list)
  b.token(k_ident, "beta")
  b.finish_node()
  b.finish_node()
  b.token(k_ws, " ")
  b.start_node(k_list)
  b.token(k_ident, "gamma")
  b.finish_node()
  b.finish_node()
  let green0 = b.finish()
  assert_eq(green0.text(), "alpha beta gamma")

  // Edit "gamma" at [11, 16) -> "GAMMA_NEW".
  let edit = @coppice.TextEdit::new(
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(11),
      @coppice.TextSize::from_int(16),
    ),
    "GAMMA_NEW",
  )
  let rc = @coppice.ReuseCursor::new(green0, [edit])
  assert_eq(
    rc.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(10)),
  )
  assert_eq(
    rc.try_reuse(@coppice.TextSize::from_int(0), k_wrap).unwrap().text(),
    "alpha beta",
  )
  assert_false(
    rc.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_wrap,
      @coppice.TextSize::from_int(1),
    ),
  )
  assert_eq(
    rc
    .try_reuse_any(
      @coppice.TextSize::from_int(0),
      lookahead_len=@coppice.TextSize::from_int(1),
    )
    .unwrap()
    .text(),
    "alpha",
  )
  assert_true(
    rc.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_list,
      @coppice.TextSize::from_int(5),
    ),
  )
  assert_false(
    rc.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_list,
      @coppice.TextSize::from_int(6),
    ),
  )

  // Non-strict mode: replacement at [11, 16) allows end == 11, rejects end == 12.
  let rc_lax = @coppice.ReuseCursor::new(green0, [edit], strict_boundary=false)
  assert_eq(
    rc_lax.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(11)),
  )
  assert_true(
    rc_lax.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_wrap,
      @coppice.TextSize::from_int(1),
    ),
  )
  assert_false(
    rc_lax.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_wrap,
      @coppice.TextSize::from_int(2),
    ),
  )

  // Pure insertion at 11 in non-strict mode still blocks end == 11.
  let ins = @coppice.TextEdit::new(
    @coppice.TextRange::empty(@coppice.TextSize::from_int(11)),
    "X",
  )
  let rc_ins = @coppice.ReuseCursor::new(green0, [ins], strict_boundary=false)
  assert_eq(
    rc_ins.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(10)),
  )
  assert_true(
    rc_ins.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_wrap,
      @coppice.TextSize::from_int(0),
    ),
  )
  assert_false(
    rc_ins.can_reuse_with_lookahead(
      @coppice.TextSize::from_int(0),
      k_wrap,
      @coppice.TextSize::from_int(1),
    ),
  )

  // High-water mark tracking.
  rc.record_lookahead(@coppice.TextSize::from_int(9))
  assert_eq(rc.lookahead_high_water(), @coppice.TextSize::from_int(9))
  assert_true(rc.try_reuse(@coppice.TextSize::from_int(0), k_list) is Some(_))
  rc.record_lookahead(@coppice.TextSize::from_int(3))
  assert_eq(rc.lookahead_high_water(), @coppice.TextSize::from_int(9))
  rc.record_lookahead(@coppice.TextSize::from_int(11))
  assert_true(rc.try_reuse(@coppice.TextSize::from_int(0), k_list) is None)
  rc.reset_lookahead()
  assert_eq(rc.lookahead_high_water(), @coppice.TextSize::zero())
  assert_true(rc.try_reuse(@coppice.TextSize::from_int(0), k_list) is Some(_))

  // safe_reuse_end and try_reuse/try_reuse_any agree on lookahead_high_water > new_doc_len
  // even with empty edits or past the last edit.
  let rc_empty = @coppice.ReuseCursor::new(green0, [])
  rc_empty.record_lookahead(@coppice.TextSize::from_int(16))
  assert_eq(
    rc_empty.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(16)),
  )
  assert_true(
    rc_empty.try_reuse(@coppice.TextSize::from_int(0), k_wrap) is Some(_),
  )
  assert_true(rc_empty.try_reuse_any(@coppice.TextSize::from_int(0)) is Some(_))
  rc_empty.record_lookahead(@coppice.TextSize::from_int(17))
  assert_eq(rc_empty.safe_reuse_end(@coppice.TextSize::from_int(0)), None)
  assert_true(
    rc_empty.try_reuse(@coppice.TextSize::from_int(0), k_wrap) is None,
  )
  assert_true(rc_empty.try_reuse_any(@coppice.TextSize::from_int(0)) is None)

  let early_edit = @coppice.TextEdit::new(
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(0),
      @coppice.TextSize::from_int(5),
    ),
    "A",
  )
  // New document length is 16 - 4 = 12; offset 7 ("gamma") is past the last edit.
  let rc_tail = @coppice.ReuseCursor::new(green0, [early_edit])
  rc_tail.record_lookahead(@coppice.TextSize::from_int(12))
  assert_eq(
    rc_tail.safe_reuse_end(@coppice.TextSize::from_int(7)),
    Some(@coppice.TextSize::from_int(12)),
  )
  assert_eq(
    rc_tail.try_reuse(@coppice.TextSize::from_int(7), k_list).unwrap().text(),
    "gamma",
  )
  assert_eq(
    rc_tail.try_reuse_any(@coppice.TextSize::from_int(7)).unwrap().text(),
    "gamma",
  )
  rc_tail.record_lookahead(@coppice.TextSize::from_int(13))
  assert_eq(rc_tail.safe_reuse_end(@coppice.TextSize::from_int(7)), None)
  assert_true(rc_tail.try_reuse(@coppice.TextSize::from_int(7), k_list) is None)
  assert_true(rc_tail.try_reuse_any(@coppice.TextSize::from_int(7)) is None)
}

///|
test "LineIndex UTF-16 surrogate pairs, CJK, CRLF/CR/LF, mid-char rejection, and Int32 overflow guard" {
  let text = "a😀日本語\r\n🚀b\r漢字😀"
  let idx = @coppice.LineIndex::new(text)
  assert_eq(idx.line_count(), 3)
  assert_false(idx.is_ascii_only())
  assert_false(idx.is_line_ascii(0))
  assert_false(idx.is_line_ascii(1))
  assert_false(idx.is_line_ascii(2))

  // Mid-surrogate UTF-16 offset (offset 2 splits 😀 at [1, 3)) stops before 😀 in UTF-8/UTF-32.
  assert_eq(
    idx.line_col(@coppice.TextSize::from_int(2)),
    @coppice.LineCol::new(0, 2),
  )
  assert_eq(
    idx.line_col_utf8(@coppice.TextSize::from_int(2), text),
    @coppice.LineCol::new(0, 1),
  )
  assert_eq(
    idx.line_col_utf32(@coppice.TextSize::from_int(2), text),
    @coppice.LineCol::new(0, 1),
  )
  // After 😀 + 日本語 -> UTF-16 col 6, UTF-8 byte col 14, UTF-32 scalar col 5.
  assert_eq(
    idx.line_col_utf8(@coppice.TextSize::from_int(6), text),
    @coppice.LineCol::new(0, 14),
  )
  assert_eq(
    idx.offset_from_utf8(@coppice.LineCol::new(0, 14), text),
    Some(@coppice.TextSize::from_int(6)),
  )
  assert_eq(
    idx.line_col_utf32(@coppice.TextSize::from_int(6), text),
    @coppice.LineCol::new(0, 5),
  )
  assert_eq(
    idx.offset_from_utf32(@coppice.LineCol::new(0, 5), text),
    Some(@coppice.TextSize::from_int(6)),
  )
  // Mid-character UTF-8 byte columns return None.
  assert_eq(idx.offset_from_utf8(@coppice.LineCol::new(0, 2), text), None)
  assert_eq(idx.offset_from_utf8(@coppice.LineCol::new(0, 6), text), None)
  // Line 2 end (after trailing emoji): UTF-16 offset 16, UTF-8 byte col 10, UTF-32 col 3.
  assert_eq(
    idx.offset_from_utf8(@coppice.LineCol::new(2, 10), text),
    Some(@coppice.TextSize::from_int(16)),
  )
  assert_eq(
    idx.offset_from_utf32(@coppice.LineCol::new(2, 3), text),
    Some(@coppice.TextSize::from_int(16)),
  )
  // Int32 overflow guard on large column offsets on non-zero-start lines.
  assert_eq(idx.offset(@coppice.LineCol::new(1, 2147483647)), None)
  assert_eq(
    idx.offset_clamped(@coppice.LineCol::new(1, 2147483647)),
    @coppice.TextSize::from_int(11),
  )
  assert_eq(
    idx.offset_clamped(@coppice.LineCol::new(-1, 5)),
    @coppice.TextSize::zero(),
  )
  assert_eq(
    idx.offset_clamped(@coppice.LineCol::new(99, 0)),
    @coppice.TextSize::from_int(16),
  )
}

///|
test "diff_trees strips duplicate separators between Patience anchors and skips structural no-op edits" {
  let build_sep = (a : String, d : String) => {
    let b = @coppice.GreenNodeBuilder::new()
    b.start_node(k_root)
    b.start_node(k_list)
    b.token(k_ident, a)
    b.finish_node()
    b.token(k_ws, " ")
    b.start_node(k_list)
    b.token(k_ident, "middle_one")
    b.finish_node()
    b.token(k_ws, " ")
    b.start_node(k_list)
    b.token(k_ident, "middle_two")
    b.finish_node()
    b.token(k_ws, " ")
    b.start_node(k_list)
    b.token(k_ident, d)
    b.finish_node()
    b.finish_node()
    b.finish()
  }
  let g0 = build_sep("first", "last")
  let g1 = build_sep("FIRST_EDITED", "LAST_EDITED")
  let edits = @coppice.diff_trees(g0, g1)
  assert_eq(edits.length(), 2)
  assert_eq(edits[0].replacement, "FIRST_EDITED")
  assert_eq(edits[1].replacement, "LAST_EDITED")
  assert_eq(@coppice.apply_edits(g0.text(), edits), g1.text())

  // Structural-only rewrite (re-wrapping & splitting tokens with identical surface text) -> 0 edits.
  let b_old = @coppice.GreenNodeBuilder::new()
  b_old.start_node(k_root)
  b_old.token(k_ident, "foobar")
  b_old.finish_node()
  let old_struct = b_old.finish()

  let b_new = @coppice.GreenNodeBuilder::new()
  b_new.start_node(k_root)
  b_new.start_node(k_wrap)
  b_new.token(k_ident, "foo")
  b_new.token(k_ident, "bar")
  b_new.finish_node()
  b_new.finish_node()
  let new_struct = b_new.finish()
  assert_eq(@coppice.diff_trees(old_struct, new_struct), [])
}

///|
test "ReuseCursor adjacent edits (replacements, consecutive deletions, double insertions) and lookahead high-water" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_list)
  b.token(k_ident, "aaaa")
  b.finish_node()
  b.start_node(k_list)
  b.token(k_ident, "bbbb")
  b.finish_node()
  b.start_node(k_list)
  b.token(k_ident, "cccc")
  b.finish_node()
  b.finish_node()
  let green0 = b.finish()

  // Adjacent replacements: [0, 4)->"X" and [4, 8)->"Y" -> new doc "XYcccc".
  let adj_repl : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(0),
        @coppice.TextSize::from_int(4),
      ),
      "X",
    ),
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(4),
        @coppice.TextSize::from_int(8),
      ),
      "Y",
    ),
  ]
  let rc_adj = @coppice.ReuseCursor::new(
    green0,
    adj_repl,
    strict_boundary=false,
  )
  assert_eq(rc_adj.old_offset_of(@coppice.TextSize::from_int(0)), None)
  assert_eq(rc_adj.old_offset_of(@coppice.TextSize::from_int(1)), None)
  assert_eq(
    rc_adj.old_offset_of(@coppice.TextSize::from_int(2)),
    Some(@coppice.TextSize::from_int(8)),
  )
  assert_eq(
    rc_adj.try_reuse(@coppice.TextSize::from_int(2), k_list).unwrap().text(),
    "cccc",
  )

  // Consecutive pure deletions: [0, 4)->"" and [4, 8)->"" -> new doc "cccc".
  let adj_del : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(0),
        @coppice.TextSize::from_int(4),
      ),
      "",
    ),
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(4),
        @coppice.TextSize::from_int(8),
      ),
      "",
    ),
  ]
  let rc_del = @coppice.ReuseCursor::new(green0, adj_del, strict_boundary=false)
  assert_eq(
    rc_del.old_offset_of(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(8)),
  )
  assert_eq(
    rc_del.try_reuse(@coppice.TextSize::from_int(0), k_list).unwrap().text(),
    "cccc",
  )
  let rc_del_strict = @coppice.ReuseCursor::new(
    green0,
    adj_del,
    strict_boundary=true,
  )
  assert_eq(rc_del_strict.old_offset_of(@coppice.TextSize::from_int(0)), None)

  // Two pure insertions at the same offset 4: [4,4)->"P" and [4,4)->"Q" -> "aaaaPQbbbbcccc".
  let dbl_ins : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::new(
      @coppice.TextRange::empty(@coppice.TextSize::from_int(4)),
      "P",
    ),
    @coppice.TextEdit::new(
      @coppice.TextRange::empty(@coppice.TextSize::from_int(4)),
      "Q",
    ),
  ]
  let rc_ins = @coppice.ReuseCursor::new(green0, dbl_ins, strict_boundary=false)
  assert_eq(rc_ins.old_offset_of(@coppice.TextSize::from_int(4)), None)
  assert_eq(rc_ins.old_offset_of(@coppice.TextSize::from_int(5)), None)
  assert_eq(
    rc_ins.old_offset_of(@coppice.TextSize::from_int(6)),
    Some(@coppice.TextSize::from_int(4)),
  )
  assert_eq(
    rc_ins.try_reuse(@coppice.TextSize::from_int(10), k_list).unwrap().text(),
    "cccc",
  )
}

///|
struct IdentTokAst {
  syntax : @coppice.SyntaxToken
}

///|
impl @coppice.AstToken for IdentTokAst with fn can_cast(kind) {
  kind == k_ident
}

///|
impl @coppice.AstToken for IdentTokAst with fn cast(tok) {
  if tok.kind() == k_ident {
    Some({ syntax: tok, })
  } else {
    None
  }
}

///|
impl @coppice.AstToken for IdentTokAst with fn syntax(self) {
  self.syntax
}

///|
test "SyntaxEditor subtree ownership, fresh cursors, empty insertions, ForeignElement, and InvalidRootEdit" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_wrap)
  b.start_node(k_list)
  b.token(k_ident, "a")
  b.finish_node()
  b.token(k_ws, " ")
  b.start_node(k_list)
  b.token(k_ident, "b")
  b.finish_node()
  b.finish_node()
  b.token(k_ws, " ")
  b.start_node(k_list)
  b.token(k_ident, "c")
  b.finish_node()
  b.finish_node()
  let green = b.finish()
  let root = @coppice.SyntaxNode::new_root(green)
  let wrap = root.first_child_of_kind(k_wrap).unwrap()
  let sibling_c = wrap.next_sibling().unwrap()
  let wrap_children : Array[@coppice.SyntaxNode] = wrap.children().collect()

  // Subtree-anchored editor edits strictly relative to `wrap`.
  let sub_ed = @coppice.SyntaxEditor::new(wrap)
  assert_true(sub_ed.is_empty())
  assert_eq(sub_ed.edit_count(), 0)
  sub_ed.replace(
    wrap_children[0].to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "AA")),
  )
  sub_ed.replace_with_many(wrap_children[1].to_element(), [
    @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "B1")),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "B2")),
  ])
  assert_false(sub_ed.is_empty())
  assert_eq(sub_ed.edit_count(), 2)
  let updated_wrap = sub_ed.finish()
  assert_eq(updated_wrap.text(), "AA B1B2")

  // Fresh Red Tree wrappers derived from `root` (separate wrapper allocations) work on subtree editor.
  let fresh_tok_a = root
    .token_at_offset(@coppice.TextSize::from_int(0))
    .left_biased()
    .unwrap()
  let fresh_list_b = @coppice.SyntaxNodePtr::new(wrap_children[1])
    .to_node(root)
    .unwrap()
  let fresh_ed = @coppice.SyntaxEditor::new(wrap)
  fresh_ed.replace(
    fresh_tok_a.to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "FRESH_A")),
  )
  fresh_ed.replace(
    fresh_list_b.to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "FRESH_B")),
  )
  assert_eq(fresh_ed.finish().text(), "FRESH_A FRESH_B")

  // clear() empties queued edits.
  sub_ed.clear()
  assert_true(sub_ed.is_empty())
  assert_eq(sub_ed.edit_count(), 0)
  assert_true(physical_equal(sub_ed.finish(), wrap.green()))

  // replace_with_many with empty slice deletes element.
  let del_ed = @coppice.SyntaxEditor::new(wrap)
  del_ed.replace_with_many(wrap_children[1].to_element(), [])
  assert_eq(del_ed.finish().text(), "a ")

  // delete() on SyntaxElement.
  let del_ed2 = @coppice.SyntaxEditor::new(wrap)
  del_ed2.delete(wrap_children[0].to_element())
  assert_eq(del_ed2.finish().text(), " b")

  // Empty insert_before / insert_after validates targets and preserves identity when valid.
  let empty_ok = @coppice.SyntaxEditor::new(wrap)
  empty_ok.insert_before(wrap_children[0].to_element(), [])
  empty_ok.insert_after(wrap_children[1].to_element(), [])
  assert_true(physical_equal(empty_ok.finish(), wrap.green()))

  let empty_foreign_before = @coppice.SyntaxEditor::new(wrap)
  empty_foreign_before.insert_before(sibling_c.to_element(), [])
  assert_true(
    expect_err(() => empty_foreign_before.finish())
    is Some(@coppice.ForeignElement),
  )

  let empty_foreign_after = @coppice.SyntaxEditor::new(wrap)
  empty_foreign_after.insert_after(root.to_element(), [])
  assert_true(
    expect_err(() => empty_foreign_after.finish())
    is Some(@coppice.ForeignElement),
  )

  let empty_root_before = @coppice.SyntaxEditor::new(root)
  empty_root_before.insert_before(root.to_element(), [])
  assert_true(
    expect_err(() => empty_root_before.finish())
    is Some(@coppice.InvalidRootEdit),
  )

  let empty_root_after = @coppice.SyntaxEditor::new(root)
  empty_root_after.insert_after(root.to_element(), [])
  assert_true(
    expect_err(() => empty_root_after.finish())
    is Some(@coppice.InvalidRootEdit),
  )

  let empty_conflict = @coppice.SyntaxEditor::new(root)
  empty_conflict.delete(wrap.to_element())
  empty_conflict.insert_before(wrap_children[0].to_element(), [])
  assert_true(
    expect_err(() => empty_conflict.finish())
    is Some(@coppice.OverlappingEdits(_, _)),
  )

  // ForeignElement detection: ancestor (`root`), sibling (`sibling_c`), and separate Red Tree root.
  let ed_anc = @coppice.SyntaxEditor::new(wrap)
  ed_anc.delete(root.to_element())
  assert_true(
    expect_err(() => ed_anc.finish()) is Some(@coppice.ForeignElement),
  )

  let ed_sib = @coppice.SyntaxEditor::new(wrap)
  ed_sib.delete(sibling_c.to_element())
  assert_true(
    expect_err(() => ed_sib.finish()) is Some(@coppice.ForeignElement),
  )

  let other_root = @coppice.SyntaxNode::new_root(green)
  let ed_foreign = @coppice.SyntaxEditor::new(root)
  ed_foreign.delete(other_root.first_child().unwrap().to_element())
  assert_true(
    expect_err(() => ed_foreign.finish()) is Some(@coppice.ForeignElement),
  )

  // Order-independent root edit validation -> InvalidRootEdit.
  let repl_node = @coppice.GreenElement::Node(
    @coppice.GreenNode::new(k_root, []),
  )
  let extra_tok = @coppice.GreenElement::Token(
    @coppice.GreenToken::new(k_ident, "x"),
  )

  let r_then_i = @coppice.SyntaxEditor::new(root)
  r_then_i.replace(root.to_element(), repl_node)
  r_then_i.insert_after(root.to_element(), [extra_tok])
  assert_true(
    expect_err(() => r_then_i.finish()) is Some(@coppice.InvalidRootEdit),
  )

  let i_then_r = @coppice.SyntaxEditor::new(root)
  i_then_r.insert_before(root.to_element(), [extra_tok])
  i_then_r.replace(root.to_element(), repl_node)
  assert_true(
    expect_err(() => i_then_r.finish()) is Some(@coppice.InvalidRootEdit),
  )

  let i_only = @coppice.SyntaxEditor::new(root)
  i_only.insert_after(root.to_element(), [extra_tok])
  assert_true(
    expect_err(() => i_only.finish()) is Some(@coppice.InvalidRootEdit),
  )

  let r_many_root = @coppice.SyntaxEditor::new(root)
  r_many_root.replace_with_many(root.to_element(), [repl_node, repl_node])
  assert_true(
    expect_err(() => r_many_root.finish()) is Some(@coppice.InvalidRootEdit),
  )

  let r_empty_root = @coppice.SyntaxEditor::new(root)
  r_empty_root.replace_with_many(root.to_element(), [])
  assert_true(
    expect_err(() => r_empty_root.finish()) is Some(@coppice.InvalidRootEdit),
  )

  let r_tok_root = @coppice.SyntaxEditor::new(root)
  r_tok_root.replace(root.to_element(), extra_tok)
  assert_true(
    expect_err(() => r_tok_root.finish()) is Some(@coppice.InvalidRootEdit),
  )

  let del_root = @coppice.SyntaxEditor::new(root)
  del_root.delete(root.to_element())
  assert_true(
    expect_err(() => del_root.finish()) is Some(@coppice.InvalidRootEdit),
  )
}

///|
test "SyntaxNode/SyntaxToken/SyntaxElement concise Debug, lossless Show, and deep debug_dump" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  for _ in 0..<600 {
    b.start_node(k_wrap)
  }
  b.token(k_ident, "leaf")
  for _ in 0..<600 {
    b.finish_node()
  }
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let tok = root.first_leaf_token().unwrap()
  let deep_parent = tok.parent()

  // Show outputs lossless text.
  assert_eq(Show::to_string(root), "leaf")
  assert_eq(Show::to_string(tok), "leaf")
  assert_eq(Show::to_string(deep_parent.to_element()), "leaf")
  assert_eq(Show::to_string(tok.to_element()), "leaf")

  // Debug is O(1) concise and never recursively dumps parent.
  let node_dbg = Debug::to_repr(deep_parent).to_string()
  let tok_dbg = Debug::to_repr(tok).to_string()
  assert_true(node_dbg.length() < 120)
  assert_true(tok_dbg.length() < 120)
  assert_false(node_dbg.contains("parent"))
  assert_false(tok_dbg.contains("parent"))
  assert_true(node_dbg.contains("SyntaxNode"))
  assert_true(tok_dbg.contains("SyntaxToken"))
  assert_true(tok_dbg.contains("leaf"))

  // Iterative debug_dump handles deep trees without stack overflow.
  let dump = root.debug_dump(kind_name)
  assert_true(dump.has_prefix("ROOT@0..4\n"))
  assert_true(dump.contains("IDENT@0..4 \"leaf\"\n"))
}

///|
test "ReuseCursor no-op filtering, pure-insertion non-strict reuse, and safe_reuse_end high-water" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_list)
  b.token(k_ident, "aaaa")
  b.finish_node()
  b.start_node(k_list)
  b.token(k_ident, "bbbb")
  b.finish_node()
  b.start_node(k_list)
  b.token(k_ident, "cccc")
  b.finish_node()
  b.finish_node()
  let green0 = b.finish()

  // Empty no-op edits never poison reuse even in strict mode.
  let noops : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::insert(@coppice.TextSize::from_int(0), ""),
    @coppice.TextEdit::insert(@coppice.TextSize::from_int(4), ""),
    @coppice.TextEdit::insert(@coppice.TextSize::from_int(12), ""),
  ]
  let rc_noop = @coppice.ReuseCursor::new(green0, noops, strict_boundary=true)
  assert_eq(
    rc_noop.old_offset_of(@coppice.TextSize::from_int(4)),
    Some(@coppice.TextSize::from_int(4)),
  )
  assert_eq(
    rc_noop.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(12)),
  )
  assert_eq(
    rc_noop.try_reuse(@coppice.TextSize::from_int(4), k_list).unwrap().text(),
    "bbbb",
  )

  // Out-of-bounds empty no-op edit is still rejected.
  let oob_err = expect_err(() => {
    @coppice.ReuseCursor::new(green0, [
      @coppice.TextEdit::insert(@coppice.TextSize::from_int(99), ""),
    ])
  })
  assert_true(oob_err is Some(@coppice.EditOutOfBounds(_, _)))

  // Pure insertion at 4 in strict_boundary=false allows reusing "bbbb" immediately after it.
  let ins = @coppice.TextEdit::insert(@coppice.TextSize::from_int(4), "PQ")
  let rc_ins = @coppice.ReuseCursor::new(green0, [ins], strict_boundary=false)
  assert_eq(
    rc_ins.old_offset_of(@coppice.TextSize::from_int(6)),
    Some(@coppice.TextSize::from_int(4)),
  )
  assert_eq(
    rc_ins.safe_reuse_end(@coppice.TextSize::from_int(6)),
    Some(@coppice.TextSize::from_int(14)),
  )
  assert_eq(
    rc_ins.try_reuse(@coppice.TextSize::from_int(6), k_list).unwrap().text(),
    "bbbb",
  )

  // Two pure insertions at 4 and 8: safe_reuse_end(5) stops at 8.
  let two_ins : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::insert(@coppice.TextSize::from_int(4), "P"),
    @coppice.TextEdit::insert(@coppice.TextSize::from_int(8), "Q"),
  ]
  let rc_two = @coppice.ReuseCursor::new(green0, two_ins, strict_boundary=false)
  assert_eq(
    rc_two.safe_reuse_end(@coppice.TextSize::from_int(5)),
    Some(@coppice.TextSize::from_int(8)),
  )
  assert_eq(
    rc_two.safe_reuse_end(@coppice.TextSize::from_int(10)),
    Some(@coppice.TextSize::from_int(14)),
  )
  assert_eq(
    rc_two.try_reuse(@coppice.TextSize::from_int(10), k_list).unwrap().text(),
    "cccc",
  )

  // safe_reuse_end respects lookahead_high_water.
  let edit = @coppice.TextEdit::new(
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(8),
      @coppice.TextSize::from_int(12),
    ),
    "CCCC",
  )
  let rc_hw = @coppice.ReuseCursor::new(green0, [edit], strict_boundary=true)
  assert_eq(
    rc_hw.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(7)),
  )
  rc_hw.record_lookahead(@coppice.TextSize::from_int(7))
  assert_eq(
    rc_hw.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(7)),
  )
  rc_hw.record_lookahead(@coppice.TextSize::from_int(8))
  assert_eq(rc_hw.safe_reuse_end(@coppice.TextSize::from_int(0)), None)
  rc_hw.reset_lookahead()
  assert_eq(
    rc_hw.safe_reuse_end(@coppice.TextSize::from_int(0)),
    Some(@coppice.TextSize::from_int(7)),
  )
}

///|
test "SyntaxText green traversal preserves zero-length tokens at end and never escapes subtree" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_list)
  b.token(k_ident, "hi")
  b.token(k_empty, "")
  b.finish_node()
  b.start_node(k_wrap)
  b.token(k_empty, "")
  b.token(k_empty, "")
  b.finish_node()
  b.token(k_ident, "after")
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let list = root.first_child_of_kind(k_list).unwrap()
  let wrap = root.first_child_of_kind(k_wrap).unwrap()

  let chunks : Array[String] = []
  list.syntax_text().for_each_chunk(s => chunks.push(s))
  assert_eq(chunks, ["hi", ""])
  assert_true(list.syntax_text().equals_str("hi"))
  assert_false(list.syntax_text().contains_char('a'))
  assert_true(list.syntax_text().contains_char('i'))

  let empty_chunks : Array[String] = []
  wrap.syntax_text().for_each_chunk(s => empty_chunks.push(s))
  assert_eq(empty_chunks, ["", ""])
  assert_true(wrap.syntax_text().is_empty())
  assert_true(wrap.syntax_text().equals_str(""))
  assert_false(wrap.syntax_text().contains_char('a'))

  // Equality across different tokenizations with embedded zero-length tokens.
  let b2 = @coppice.GreenNodeBuilder::new()
  b2.start_node(k_root)
  b2.token(k_empty, "")
  b2.token(k_ident, "h")
  b2.token(k_empty, "")
  b2.token(k_ident, "i")
  b2.finish_node()
  let other = @coppice.SyntaxNode::new_root(b2.finish())
  assert_eq(list.syntax_text(), other.syntax_text())
}

///|
test "NodeCache exact eviction accounting, hit rates, reset_stats, total counts, and GreenNode::with_kind" {
  let cache = @coppice.NodeCache::new(max_nodes=2, max_tokens=2)
  assert_eq(cache.stats().token_hit_rate(), 0.0)
  assert_eq(cache.stats().node_hit_rate(), 0.0)

  let t1 = cache.token(k_ident, "t1")
  let t2 = cache.token(k_ident, "t2")
  assert_eq(cache.token_count(), 2)
  assert_eq(cache.total_token_count(), 2)
  let _ = cache.token(k_ident, "t3")
  assert_eq(cache.stats().evictions, 0)
  assert_eq(cache.token_count(), 1)
  assert_eq(cache.total_token_count(), 3)
  let t1_again = cache.token(k_ident, "t1")
  assert_true(physical_equal(t1, t1_again))
  assert_eq(cache.token_count(), 2)
  assert_eq(cache.total_token_count(), 3)
  let _ = cache.token(k_ident, "t4")
  assert_eq(cache.stats().evictions, 1)
  assert_eq(cache.total_token_count(), 3)

  // Same exact accounting for nodes.
  let ncache = @coppice.NodeCache::new(max_nodes=2, max_tokens=0)
  let e1 = @coppice.GreenElement::Token(t1)
  let e2 = @coppice.GreenElement::Token(t2)
  let n1 = ncache.node(k_list, [e1])
  let _ = ncache.node(k_list, [e2])
  let _ = ncache.node(k_wrap, [e1])
  assert_eq(ncache.stats().evictions, 0)
  assert_eq(ncache.total_node_count(), 3)
  let n1_again = ncache.node(k_list, [e1])
  assert_true(physical_equal(n1, n1_again))
  assert_eq(ncache.node_count(), 2)
  assert_eq(ncache.total_node_count(), 3)
  let _ = ncache.node(k_wrap, [e2])
  assert_eq(ncache.stats().evictions, 1)
  assert_eq(ncache.total_node_count(), 3)
  assert_eq(ncache.stats().node_hits, 1)
  assert_eq(ncache.stats().node_misses, 4)
  assert_eq(ncache.stats().node_hit_rate(), 0.2)

  // reset_stats zeroes counters while keeping cached entries.
  ncache.reset_stats()
  assert_eq(ncache.stats().node_hits, 0)
  assert_eq(ncache.stats().node_misses, 0)
  assert_eq(ncache.stats().evictions, 0)
  assert_eq(ncache.total_node_count(), 3)
  let n1_post_reset = ncache.node(k_list, [e1])
  assert_true(physical_equal(n1, n1_post_reset))
  assert_eq(ncache.stats().node_hits, 1)
  assert_eq(ncache.stats().node_hit_rate(), 1.0)

  // GreenNode::with_kind short-circuits for same kind both uncached and cached.
  let hits_before = ncache.stats().node_hits
  let misses_before = ncache.stats().node_misses
  let rekinded_same_cached = n1.with_kind(k_list, cache=ncache)
  assert_true(physical_equal(rekinded_same_cached, n1))
  assert_eq(ncache.stats().node_hits, hits_before)
  assert_eq(ncache.stats().node_misses, misses_before)

  let rekinded = n1.with_kind(k_bin)
  assert_eq(rekinded.kind(), k_bin)
  assert_eq(rekinded.text(), n1.text())
  assert_eq(rekinded, @coppice.GreenNode::new(k_bin, [e1]))
  let rekinded_same = n1.with_kind(k_list)
  assert_true(physical_equal(rekinded_same, n1))
  let rekinded_cached1 = n1.with_kind(k_bin, cache=ncache)
  let rekinded_cached2 = n1.with_kind(k_bin, cache=ncache)
  assert_true(physical_equal(rekinded_cached1, rekinded_cached2))
}

///|
test "diff_trees eliminates coalesced no-ops and aligns duplicate items in Patience gaps" {
  // Coalesced cancel-out: deleting "o" at end of child 0 + inserting "o" at start of child 1 -> 0 edits.
  let b_old = @coppice.GreenNodeBuilder::new()
  b_old.start_node(k_root)
  b_old.start_node(k_list)
  b_old.token(k_ident, "fo")
  b_old.token(k_ident, "o")
  b_old.finish_node()
  b_old.start_node(k_list)
  b_old.token(k_ident, "bar")
  b_old.finish_node()
  b_old.finish_node()
  let old_cancel = b_old.finish()

  let b_new = @coppice.GreenNodeBuilder::new()
  b_new.start_node(k_root)
  b_new.start_node(k_list)
  b_new.token(k_ident, "fo")
  b_new.finish_node()
  b_new.start_node(k_list)
  b_new.token(k_ident, "o")
  b_new.token(k_ident, "bar")
  b_new.finish_node()
  b_new.finish_node()
  let new_cancel = b_new.finish()
  assert_eq(@coppice.diff_trees(old_cancel, new_cancel), [])

  // Duplicate items inside a Patience gap align via lcs_anchors_small -> 3 minimal edits.
  let build_dup = (x : String, y : String, z : String) => {
    let b = @coppice.GreenNodeBuilder::new()
    b.start_node(k_root)
    b.token(k_ident, "UNIQUE_HEAD")
    b.token(k_ident, x)
    b.token(k_ws, "DUP")
    b.token(k_ident, y)
    b.token(k_ws, "DUP")
    b.token(k_ident, z)
    b.token(k_ident, "UNIQUE_TAIL")
    b.finish_node()
    b.finish()
  }
  let g0 = build_dup("x1", "y1", "z1")
  let g1 = build_dup("X2", "Y2", "Z2")
  let edits = @coppice.diff_trees(g0, g1)
  assert_eq(edits.length(), 3)
  assert_eq(edits[0].replacement, "X2")
  assert_eq(edits[1].replacement, "Y2")
  assert_eq(edits[2].replacement, "Z2")
  assert_eq(@coppice.apply_edits(g0.text(), edits), g1.text())
}

///|
test "GreenNodeBuilder clear retains NodeCache and resets depth" {
  let cache = @coppice.NodeCache::new()
  let b = @coppice.GreenNodeBuilder::with_cache(cache)
  b.start_node(k_root)
  b.token(k_ident, "a")
  b.clear()
  assert_eq(b.current_depth(), 0)
  b.start_node(k_root)
  b.token(k_ident, "a")
  b.finish_node()
  let (g, _) = b.finish_with_cache()
  assert_eq(g.text(), "a")
  assert_true(cache.stats().token_hits >= 1)
}

///|
test "panic GreenNodeBuilder rejects stale checkpoint aliased by earlier wrap" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  let cp1 = b.checkpoint()
  b.token(k_ident, "a")
  b.token(k_ident, "b")
  let cp2 = b.checkpoint()
  b.token(k_ident, "c")
  b.start_node_at(cp1, k_wrap)
  b.finish_node()
  // Buffer grows back to index 2; cp2 was swallowed by cp1 and must still be rejected.
  b.token(k_ident, "d")
  b.start_node_at(cp2, k_bin)
}

///|
test "panic GreenNodeBuilder rejects checkpoint from closed sibling scope at same depth" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_list)
  b.token(k_ident, "a")
  let stale_cp = b.checkpoint()
  b.token(k_ident, "b")
  b.finish_node()
  b.start_node(k_list)
  b.token(k_ident, "d")
  b.start_node_at(stale_cp, k_wrap)
}

///|
test "panic GreenNodeBuilder rejects checkpoint invalidated by clear" {
  let b = @coppice.GreenNodeBuilder::new()
  let cp = b.checkpoint()
  b.clear()
  b.start_node_at(cp, k_root)
}

///|
test "panic GreenNodeBuilder rejects checkpoint invalidated by finish" {
  let b = @coppice.GreenNodeBuilder::new()
  let cp = b.checkpoint()
  b.start_node(k_root)
  b.token(k_ident, "a")
  b.finish_node()
  let _ = b.finish()
  b.start_node_at(cp, k_root)
}

///|
test "panic SyntaxElement::replace_with aborts when replacing root node with token" {
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.token(k_ident, "a")
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let _ = root
    .to_element()
    .replace_with(
      @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "b")),
    )
}

///|
test "SyntaxNodePtr subtree containment, LineIndex CRLF round-trip, and zero-length token_at_offset" {
  // SyntaxNodePtr::to_node never escapes non-root `root` with identical range.
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_wrap)
  b.start_node(k_list)
  b.token(k_ident, "x")
  b.finish_node()
  b.finish_node()
  b.finish_node()
  let doc_root = @coppice.SyntaxNode::new_root(b.finish())
  let wrap = doc_root.first_child().unwrap()
  let list = wrap.first_child().unwrap()
  let root_ptr = @coppice.SyntaxNodePtr::new(doc_root)
  let list_ptr = @coppice.SyntaxNodePtr::new(list)
  assert_eq(root_ptr.to_node(doc_root), Some(doc_root))
  assert_eq(root_ptr.to_node(wrap), None)
  assert_eq(list_ptr.to_node(wrap), Some(list))

  // LineIndex CRLF consistency, bounds-checked is_line_ascii, and round-trip clamping.
  let crlf = "ab\r\na😀\r\nend"
  let li = @coppice.LineIndex::new(crlf)
  assert_eq(li.line_count(), 3)
  assert_true(li.is_line_ascii(0))
  assert_false(li.is_line_ascii(1))
  assert_true(li.is_line_ascii(2))
  assert_false(li.is_line_ascii(-1))
  assert_false(li.is_line_ascii(3))

  // ASCII CRLF line 0 ("ab\r\n"): offset 3 lies between \r and \n and clamps to EOL (col 2 -> offset 2).
  assert_eq(
    li.offset(@coppice.LineCol::new(0, 2)),
    Some(@coppice.TextSize::from_int(2)),
  )
  assert_eq(li.offset(@coppice.LineCol::new(0, 3)), None)
  assert_eq(
    li.offset_clamped(@coppice.LineCol::new(0, 3)),
    @coppice.TextSize::from_int(2),
  )
  let crlf_mid0 = li.line_col(@coppice.TextSize::from_int(3))
  assert_eq(crlf_mid0, @coppice.LineCol::new(0, 2))
  assert_eq(li.offset(crlf_mid0), Some(@coppice.TextSize::from_int(2)))
  assert_eq(
    li.line_col_utf8(@coppice.TextSize::from_int(3), crlf),
    @coppice.LineCol::new(0, 2),
  )
  assert_eq(
    li.line_col_utf32(@coppice.TextSize::from_int(3), crlf),
    @coppice.LineCol::new(0, 2),
  )

  // Wide CRLF line 1 ("a😀\r\n", starts at 4, trimmed end at 7): offset 8 lies between \r and \n.
  assert_eq(
    li.offset(@coppice.LineCol::new(1, 3)),
    Some(@coppice.TextSize::from_int(7)),
  )
  assert_eq(li.offset(@coppice.LineCol::new(1, 4)), None)
  assert_eq(
    li.offset_from_utf8(@coppice.LineCol::new(1, 5), crlf),
    Some(@coppice.TextSize::from_int(7)),
  )
  assert_eq(li.offset_from_utf8(@coppice.LineCol::new(1, 6), crlf), None)
  assert_eq(
    li.offset_from_utf32(@coppice.LineCol::new(1, 2), crlf),
    Some(@coppice.TextSize::from_int(7)),
  )
  assert_eq(li.offset_from_utf32(@coppice.LineCol::new(1, 3), crlf), None)
  let crlf_mid1 = li.line_col(@coppice.TextSize::from_int(8))
  assert_eq(crlf_mid1, @coppice.LineCol::new(1, 3))
  assert_eq(li.offset(crlf_mid1), Some(@coppice.TextSize::from_int(7)))
  let crlf_mid1_u8 = li.line_col_utf8(@coppice.TextSize::from_int(8), crlf)
  assert_eq(crlf_mid1_u8, @coppice.LineCol::new(1, 5))
  assert_eq(
    li.offset_from_utf8(crlf_mid1_u8, crlf),
    Some(@coppice.TextSize::from_int(7)),
  )
  let crlf_mid1_u32 = li.line_col_utf32(@coppice.TextSize::from_int(8), crlf)
  assert_eq(crlf_mid1_u32, @coppice.LineCol::new(1, 2))
  assert_eq(
    li.offset_from_utf32(crlf_mid1_u32, crlf),
    Some(@coppice.TextSize::from_int(7)),
  )

  assert_eq(li.line_text(0, crlf).unwrap().to_owned(), "ab\r\n")
  assert_eq(li.line_text_trimmed(0, crlf).unwrap().to_owned(), "ab")
  assert_eq(li.line_text_trimmed(1, crlf).unwrap().to_owned(), "a😀")
  assert_eq(li.line_text(99, crlf), None)
  assert_eq(li.line_len(0), Some(@coppice.TextSize::from_int(2)))
  assert_eq(li.line_len(1), Some(@coppice.TextSize::from_int(3)))
  assert_eq(li.line_len(2), Some(@coppice.TextSize::from_int(3)))
  assert_eq(li.line_len(-1), None)

  let r = @coppice.TextRange::new(
    @coppice.TextSize::from_int(4),
    @coppice.TextSize::from_int(7),
  )
  assert_eq(
    li.range(r),
    (@coppice.LineCol::new(1, 0), @coppice.LineCol::new(1, 3)),
  )
  assert_eq(
    li.text_range(@coppice.LineCol::new(1, 0), @coppice.LineCol::new(1, 3)),
    Some(r),
  )
  assert_eq(
    li.text_range(@coppice.LineCol::new(1, 3), @coppice.LineCol::new(1, 0)),
    None,
  )
  assert_eq(
    li.text_range_clamped(
      @coppice.LineCol::new(1, 0),
      @coppice.LineCol::new(1, 99),
    ),
    r,
  )

  // Trailing \r at EOF, trailing \r\n at EOF, and lone surrogates.
  let cr_eof = "ab\r"
  let li_cr = @coppice.LineIndex::new(cr_eof)
  assert_eq(li_cr.line_count(), 2)
  assert_eq(li_cr.line_text_trimmed(0, cr_eof).unwrap().to_owned(), "ab")
  assert_eq(li_cr.line_text_trimmed(1, cr_eof).unwrap().to_owned(), "")
  assert_eq(
    li_cr.line_col(@coppice.TextSize::from_int(3)),
    @coppice.LineCol::new(1, 0),
  )
  assert_eq(
    li_cr.offset(@coppice.LineCol::new(1, 0)),
    Some(@coppice.TextSize::from_int(3)),
  )

  let crlf_eof = "ab\r\n"
  let li_crlf = @coppice.LineIndex::new(crlf_eof)
  assert_eq(li_crlf.line_count(), 2)
  assert_eq(li_crlf.line_text_trimmed(0, crlf_eof).unwrap().to_owned(), "ab")
  assert_eq(li_crlf.line_text_trimmed(1, crlf_eof).unwrap().to_owned(), "")
  assert_eq(
    li_crlf.line_col(@coppice.TextSize::from_int(3)),
    @coppice.LineCol::new(0, 2),
  )
  assert_eq(
    li_crlf.offset(@coppice.LineCol::new(0, 2)),
    Some(@coppice.TextSize::from_int(2)),
  )
  assert_eq(
    li_crlf.line_col(@coppice.TextSize::from_int(4)),
    @coppice.LineCol::new(1, 0),
  )
  assert_eq(
    li_crlf.offset(@coppice.LineCol::new(1, 0)),
    Some(@coppice.TextSize::from_int(4)),
  )

  let lone_str = Bytes::from_array([0x00, 0xD8, 0x61, 0x00, 0x00, 0xDC]).to_unchecked_string()
  assert_eq(lone_str.length(), 3)
  assert_eq(lone_str.code_unit_at(0), (0xD800 : UInt16))
  assert_eq(lone_str.code_unit_at(2), (0xDC00 : UInt16))
  let li_lone = @coppice.LineIndex::new(lone_str)
  assert_eq(li_lone.line_count(), 1)
  assert_false(li_lone.is_ascii_only())
  assert_eq(
    li_lone.line_col_utf8(@coppice.TextSize::from_int(3), lone_str),
    @coppice.LineCol::new(0, 7),
  )
  assert_eq(
    li_lone.offset_from_utf8(@coppice.LineCol::new(0, 7), lone_str),
    Some(@coppice.TextSize::from_int(3)),
  )
  assert_eq(
    li_lone.line_col_utf32(@coppice.TextSize::from_int(3), lone_str),
    @coppice.LineCol::new(0, 3),
  )
  assert_eq(
    li_lone.offset_from_utf32(@coppice.LineCol::new(0, 3), lone_str),
    Some(@coppice.TextSize::from_int(3)),
  )

  // Zero-length tokens at subtree start/end in token_at_offset.
  let bz = @coppice.GreenNodeBuilder::new()
  bz.start_node(k_root)
  bz.token(k_empty, "")
  bz.token(k_ident, "mid")
  bz.token(k_empty, "")
  bz.finish_node()
  let zroot = @coppice.SyntaxNode::new_root(bz.finish())
  match zroot.token_at_offset(@coppice.TextSize::from_int(0)) {
    @coppice.TokenAtOffset::Between(l, r) => {
      assert_eq(l.kind(), k_empty)
      assert_eq(r.text(), "mid")
    }
    other => fail("expected Between at start, got \{Debug::to_repr(other)}")
  }
  match zroot.token_at_offset(@coppice.TextSize::from_int(3)) {
    @coppice.TokenAtOffset::Between(l, r) => {
      assert_eq(l.text(), "mid")
      assert_eq(r.kind(), k_empty)
    }
    other => fail("expected Between at end, got \{Debug::to_repr(other)}")
  }
}

///|
test "LSP/refactoring helpers: TokenAtOffset, TextRange, TextEdit mapping, trivia, SyntaxElement, and AST helpers" {
  // TextRange helpers.
  let r = @coppice.TextRange::new(
    @coppice.TextSize::from_int(4),
    @coppice.TextSize::from_int(8),
  )
  assert_eq(
    r.cover_offset(@coppice.TextSize::from_int(2)),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(2),
      @coppice.TextSize::from_int(8),
    ),
  )
  assert_eq(
    r.cover_offset(@coppice.TextSize::from_int(10)),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(4),
      @coppice.TextSize::from_int(10),
    ),
  )
  assert_eq(
    r.clamp_offset(@coppice.TextSize::from_int(1)),
    @coppice.TextSize::from_int(4),
  )
  assert_eq(
    r.clamp_offset(@coppice.TextSize::from_int(6)),
    @coppice.TextSize::from_int(6),
  )
  assert_eq(
    r.clamp_offset(@coppice.TextSize::from_int(99)),
    @coppice.TextSize::from_int(8),
  )
  assert_eq(
    r.checked_add_offset(@coppice.TextSize::from_int(3)),
    Some(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(7),
        @coppice.TextSize::from_int(11),
      ),
    ),
  )
  assert_eq(r.checked_add_offset(@coppice.TextSize::from_int(2147483647)), None)
  assert_eq(
    @coppice.TextRange::up_to(@coppice.TextSize::from_int(5)),
    @coppice.TextRange::new(
      @coppice.TextSize::zero(),
      @coppice.TextSize::from_int(5),
    ),
  )

  // TextEdit constructors, forward/backward mapping, and sequential edits.
  let ins = @coppice.TextEdit::insert(@coppice.TextSize::from_int(5), "!")
  let del = @coppice.TextEdit::delete(
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(0),
      @coppice.TextSize::from_int(2),
    ),
  )
  let noop = @coppice.TextEdit::insert(@coppice.TextSize::from_int(3), "")
  assert_true(noop.is_noop())
  assert_false(ins.is_noop())
  assert_eq(ins.len_delta(), 1)
  assert_eq(del.len_delta(), -2)

  let r_hello = @coppice.TextRange::new(
    @coppice.TextSize::from_int(0),
    @coppice.TextSize::from_int(5),
  )
  let r_world = @coppice.TextRange::new(
    @coppice.TextSize::from_int(5),
    @coppice.TextSize::from_int(11),
  )
  assert_eq(@coppice.map_range_forward(r_hello, [ins]), r_hello)
  assert_eq(
    @coppice.map_range_forward(r_world, [ins]),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(6),
      @coppice.TextSize::from_int(12),
    ),
  )
  assert_eq(
    @coppice.map_range_backward(@coppice.map_range_forward(r_world, [ins]), [
      ins,
    ]),
    r_world,
  )
  assert_eq(
    @coppice.map_offset_forward(@coppice.TextSize::from_int(5), [ins]),
    @coppice.TextSize::from_int(6),
  )
  assert_eq(
    @coppice.map_offset_backward(@coppice.TextSize::from_int(6), [ins]),
    @coppice.TextSize::from_int(5),
  )

  let batch : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(5),
        @coppice.TextSize::from_int(7),
      ),
      "XYZ",
    ),
    del,
  ]
  assert_eq(@coppice.apply_edits("01234567", batch), "234XYZ7")
  let mid_r = @coppice.TextRange::new(
    @coppice.TextSize::from_int(2),
    @coppice.TextSize::from_int(5),
  )
  let fwd_mid = @coppice.map_range_forward(mid_r, batch)
  assert_eq(
    fwd_mid,
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(0),
      @coppice.TextSize::from_int(3),
    ),
  )
  assert_eq(@coppice.map_range_backward(fwd_mid, batch), mid_r)

  let seq_res = @coppice.apply_sequential_edits("hello", [
    @coppice.TextEdit::insert(@coppice.TextSize::from_int(5), " world"),
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(6),
        @coppice.TextSize::from_int(11),
      ),
      "coppice",
    ),
  ])
  assert_eq(seq_res, "hello coppice")

  // TokenAtOffset, leaf_tokens, non-trivia, trimmed_range, SyntaxElement, and AST helpers.
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(k_root)
  b.start_node(k_list)
  b.token(k_ws, "  ")
  b.token(k_ident, "alpha")
  b.token(k_ws, " ")
  b.token(k_num, "42")
  b.token(k_ws, " ")
  b.finish_node()
  b.start_node(k_list)
  b.token(k_ws, "   ")
  b.finish_node()
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let lists : Array[@coppice.SyntaxNode] = root.children().collect()
  let list0 = lists[0]
  let list1 = lists[1]
  let is_ws = (k : @coppice.SyntaxKind) => k == k_ws

  let between = list0.token_at_offset(@coppice.TextSize::from_int(2))
  assert_eq(between.left_biased().unwrap().text(), "  ")
  assert_eq(between.right_biased().unwrap().text(), "alpha")
  assert_eq(between.single(), None)
  assert_eq(between.iter().map(t => t.text()).collect(), ["  ", "alpha"])
  assert_eq(between.map(t => t.text()), (Some("  "), Some("alpha")))

  let single = list0.token_at_offset(@coppice.TextSize::from_int(4))
  assert_eq(single.single().unwrap().text(), "alpha")
  assert_eq(single.left_biased().unwrap().text(), "alpha")
  assert_eq(single.right_biased().unwrap().text(), "alpha")
  assert_eq(single.iter().count(), 1)
  assert_eq(single.map(t => t.text()), (Some("alpha"), None))

  let none_tok = list0.token_at_offset(@coppice.TextSize::from_int(99))
  assert_eq(none_tok.left_biased(), None)
  assert_eq(none_tok.right_biased(), None)
  assert_eq(none_tok.single(), None)
  assert_eq(none_tok.iter().count(), 0)
  assert_eq(none_tok.map(t => t.text()), (None, None))

  assert_eq(list0.leaf_tokens().map(t => t.text()).collect(), [
    "  ", "alpha", " ", "42", " ",
  ])
  assert_eq(list0.first_non_trivia_token(is_ws).unwrap().text(), "alpha")
  assert_eq(list0.last_non_trivia_token(is_ws).unwrap().text(), "42")
  assert_eq(
    list0.trimmed_range(is_ws),
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(2),
      @coppice.TextSize::from_int(10),
    ),
  )
  assert_eq(list1.first_non_trivia_token(is_ws), None)
  assert_eq(list1.last_non_trivia_token(is_ws), None)
  assert_eq(
    list1.trimmed_range(is_ws),
    @coppice.TextRange::empty(list1.text_range().start()),
  )

  let alpha_tok = list0.first_non_trivia_token(is_ws).unwrap()
  let alpha_el = alpha_tok.to_element()
  assert_eq(alpha_el.root(), root)
  assert_eq(alpha_el.ancestors().count(), 2)
  assert_eq(list0.to_element().root(), root)
  assert_eq(list0.to_element().ancestors().count(), 2)
  let replaced_tok_with_node = alpha_el.replace_with(
    @coppice.GreenElement::Node(
      @coppice.GreenNode::new(k_wrap, [
        @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "ALPHA")),
      ]),
    ),
  )
  assert_eq(replaced_tok_with_node.text(), "  ALPHA 42    ")
  let replaced_node_with_tok = list1
    .to_element()
    .replace_with(
      @coppice.GreenElement::Token(@coppice.GreenToken::new(k_ident, "END")),
    )
  assert_eq(replaced_node_with_tok.text(), "  alpha 42 END")

  let first_list : ListAst = @coppice.ast_child(root).unwrap()
  assert_eq(first_list.syntax.text(), list0.text())
  let all_lists : Array[ListAst] = @coppice.ast_children(root).collect()
  assert_eq(all_lists.length(), 2)
  let ident_ast : IdentTokAst = @coppice.ast_token(list0).unwrap()
  assert_eq(ident_ast.syntax.text(), "alpha")
  let anc_list : ListAst = @coppice.ast_ancestor(list0).unwrap()
  assert_eq(anc_list.syntax, list0)
  let no_anc : ListAst? = @coppice.ast_ancestor(root)
  assert_true(no_anc is None)
}
