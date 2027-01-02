///|
fn stress_node(
  b : @coppice.GreenNodeBuilder,
  kind : @coppice.SyntaxKind,
  body : () -> Unit,
) -> Unit {
  b.start_node(kind)
  body()
  b.finish_node()
}

///|
test "stress: deep tree (depth 500) stackless preorder, leaf scans, and root/depth" {
  let root_k = @coppice.SyntaxKind::new(0)
  let wrap_k = @coppice.SyntaxKind::new(1)
  let tok_k = @coppice.SyntaxKind::new(2)
  let depth = 500
  let b = @coppice.GreenNodeBuilder::new()
  b.start_node(root_k)
  for _ in 0..<depth {
    b.start_node(wrap_k)
  }
  b.token(tok_k, "core")
  for _ in 0..<depth {
    b.finish_node()
  }
  b.finish_node()
  let root = @coppice.SyntaxNode::new_root(b.finish())
  assert_eq(root.text(), "core")
  assert_eq(root.first_leaf_token().unwrap().text(), "core")
  assert_eq(root.last_leaf_token().unwrap().text(), "core")
  assert_eq(root.preorder_with_tokens().count(), (depth + 2) * 2)
  let tok = root.first_leaf_token().unwrap()
  assert_eq(tok.root(), root)
  assert_eq(tok.parent().depth(), depth)
  assert_eq(tok.ancestors().count(), depth + 1)
}

///|
test "stress: wide node (3000 children) O(log k) offset, pointer, and GreenNode::child_at_offset" {
  let root_k = @coppice.SyntaxKind::new(0)
  let item_k = @coppice.SyntaxKind::new(1)
  let tok_k = @coppice.SyntaxKind::new(2)
  let count = 3000
  let b = @coppice.GreenNodeBuilder::new()
  stress_node(b, root_k, () => {
    for _ in 0..<count {
      stress_node(b, item_k, () => {
        b.token(tok_k, "x")
        b.token(tok_k, ";")
      })
    }
  })
  let green = b.finish()
  let root = @coppice.SyntaxNode::new_root(green)
  let (idx, ch) = green
    .child_at_offset(@coppice.TextSize::from_int(5001))
    .unwrap()
  assert_eq(idx, 2500)
  assert_eq(ch.kind(), item_k)
  assert_true(green.child_at_offset(@coppice.TextSize::from_int(6000)) is None)

  let target_range = @coppice.TextRange::at(
    @coppice.TextSize::from_int(5000),
    @coppice.TextSize::from_int(2),
  )
  let ptr = @coppice.SyntaxNodePtr::from_parts(
    item_k,
    target_range,
    green.hash64(),
  )
  let resolved = ptr.to_node(root).unwrap()
  assert_eq(resolved.index(), 2500)
  assert_eq(resolved.text(), "x;")
}

///|
test "token_at_offset on non-root subtree never escapes same-range wrapper" {
  let root_k = @coppice.SyntaxKind::new(0)
  let wrap_k = @coppice.SyntaxKind::new(1)
  let tok_k = @coppice.SyntaxKind::new(2)
  let b = @coppice.GreenNodeBuilder::new()
  stress_node(b, root_k, () => {
    b.token(tok_k, "LEFT")
    stress_node(b, wrap_k, () => b.token(tok_k, "INNER"))
    b.token(tok_k, "RIGHT")
  })
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let wrap = root.first_child_of_kind(wrap_k).unwrap()
  match wrap.token_at_offset(wrap.text_range().start()) {
    @coppice.TokenAtOffset::Single(t) => assert_eq(t.text(), "INNER")
    other => fail("expected Single(INNER), got \{Debug::to_repr(other)}")
  }
  match wrap.token_at_offset(wrap.text_range().end()) {
    @coppice.TokenAtOffset::Single(t) => assert_eq(t.text(), "INNER")
    other => fail("expected Single(INNER), got \{Debug::to_repr(other)}")
  }
}

///|
test "multi-hunk Patience/LCS diff_trees produces exactly 2 edits on 500-item tree" {
  let root_k = @coppice.SyntaxKind::new(0)
  let fn_k = @coppice.SyntaxKind::new(1)
  let tok_k = @coppice.SyntaxKind::new(2)
  let build = (mod_a : String, mod_b : String) => {
    let b = @coppice.GreenNodeBuilder::new()
    stress_node(b, root_k, () => {
      for i in 0..<500 {
        let body = if i == 10 {
          mod_a
        } else if i == 490 {
          mod_b
        } else {
          "body_\{i}"
        }
        stress_node(b, fn_k, () => b.token(tok_k, "fn f\{i}(){\{body}}\n"))
      }
    })
    b.finish()
  }
  let g0 = build("orig_a", "orig_b")
  let g1 = build("NEW_A", "NEW_B")
  let edits = @coppice.diff_trees(g0, g1)
  assert_eq(edits.length(), 2)
  assert_eq(@coppice.apply_edits(g0.text(), edits), g1.text())
}

///|
test "SyntaxText zero-alloc comparison, SyntaxEditor multi-edit & conflict detection, ReuseCursor" {
  let root_k = @coppice.SyntaxKind::new(0)
  let item_k = @coppice.SyntaxKind::new(1)
  let id_k = @coppice.SyntaxKind::new(2)
  let ws_k = @coppice.SyntaxKind::new(3)
  let b = @coppice.GreenNodeBuilder::new()
  stress_node(b, root_k, () => {
    stress_node(b, item_k, () => b.token(id_k, "alpha"))
    b.token(ws_k, " ")
    stress_node(b, item_k, () => b.token(id_k, "beta"))
    b.token(ws_k, " ")
    stress_node(b, item_k, () => b.token(id_k, "gamma"))
  })
  let green0 = b.finish()
  let root0 = @coppice.SyntaxNode::new_root(green0)

  let st = root0.syntax_text()
  assert_true(st.equals_str("alpha beta gamma"))
  assert_false(st.equals_str("alpha beta gamxb"))
  assert_true(st.contains_char('g'))
  assert_false(st.contains_char('z'))
  assert_eq(st, root0.syntax_text())

  let items : Array[@coppice.SyntaxNode] = root0.children().collect()
  let ed = @coppice.SyntaxEditor::new(root0)
  ed.replace(
    items[0].to_element(),
    @coppice.GreenElement::Node(
      @coppice.GreenNode::new(item_k, [
        @coppice.GreenElement::Token(@coppice.GreenToken::new(id_k, "ALPHA")),
      ]),
    ),
  )
  ed.insert_after(items[2].to_element(), [
    @coppice.GreenElement::Token(@coppice.GreenToken::new(id_k, "!")),
  ])
  let green1 = ed.finish()
  assert_eq(green1.text(), "ALPHA beta gamma!")
  assert_eq(green0.text(), "alpha beta gamma")

  let bad = @coppice.SyntaxEditor::new(root0)
  bad.replace(
    items[0].to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(id_k, "x")),
  )
  bad.delete(items[0].first_token().unwrap().to_element())
  assert_true(
    expect_err(() => bad.finish()) is Some(@coppice.OverlappingEdits(_, _)),
  )

  let edit = @coppice.TextEdit::new(
    @coppice.TextRange::new(
      @coppice.TextSize::from_int(0),
      @coppice.TextSize::from_int(5),
    ),
    "ALPHA_LONG",
  )
  let rc = @coppice.ReuseCursor::new(green0, [edit])
  assert_true(rc.try_reuse(@coppice.TextSize::from_int(0), item_k) is None)
  let reused = rc.try_reuse(@coppice.TextSize::from_int(16), item_k).unwrap()
  assert_eq(reused.text(), "gamma")
  assert_true(
    physical_equal(reused, green0.child_at(4).unwrap().as_node().unwrap()),
  )
}

///|
test "per-line ASCII fast-path, TextSize add saturation, and checked_slice" {
  let text = "ascii line\n日本語 😀\nplain again"
  let li = @coppice.LineIndex::new(text)
  assert_false(li.is_ascii_only())
  assert_true(li.is_line_ascii(0))
  assert_false(li.is_line_ascii(1))
  assert_true(li.is_line_ascii(2))
  assert_eq(
    li.line_col_utf8(@coppice.TextSize::from_int(20), text),
    @coppice.LineCol::new(2, 2),
  )

  let max = @coppice.TextSize::from_int(2147483647)
  let added = max + @coppice.TextSize::from_int(100)
  assert_eq(added, max)

  let oob = @coppice.TextRange::new(
    @coppice.TextSize::from_int(0),
    @coppice.TextSize::from_int(999),
  )
  assert_true(oob.checked_slice("hi") is None)
  let ok = @coppice.TextRange::new(
    @coppice.TextSize::from_int(0),
    @coppice.TextSize::from_int(2),
  )
  assert_eq(ok.checked_slice("hi").unwrap().to_owned(), "hi")
}

///|
test "SyntaxToken navigation helpers (non-trivia & siblings)" {
  let root_k = @coppice.SyntaxKind::new(0)
  let ws_k = @coppice.SyntaxKind::new(1)
  let id_k = @coppice.SyntaxKind::new(2)
  let b = @coppice.GreenNodeBuilder::new()
  stress_node(b, root_k, () => {
    b.token(id_k, "a")
    b.token(ws_k, "  ")
    b.token(id_k, "b")
    b.token(ws_k, " ")
    b.token(id_k, "c")
  })
  let root = @coppice.SyntaxNode::new_root(b.finish())
  let first = root.first_leaf_token().unwrap()
  let is_ws = (k : @coppice.SyntaxKind) => k == ws_k
  let mid = first.next_non_trivia_token(is_ws).unwrap()
  assert_eq(mid.text(), "b")
  assert_eq(mid.prev_non_trivia_token(is_ws).unwrap().text(), "a")
  assert_eq(mid.next_non_trivia_token(is_ws).unwrap().text(), "c")
  assert_eq(mid.siblings_with_tokens(@coppice.Direction::Next).count(), 3)
}

///|
test "SyntaxEditor trie preserves untouched subtrees and rejects bidirectional conflicts" {
  let root_k = @coppice.SyntaxKind::new(0)
  let item_k = @coppice.SyntaxKind::new(1)
  let id_k = @coppice.SyntaxKind::new(2)
  let b = @coppice.GreenNodeBuilder::new()
  stress_node(b, root_k, () => {
    for i in 0..<2000 {
      stress_node(b, item_k, () => b.token(id_k, "v\{i}"))
    }
  })
  let green0 = b.finish()
  let root0 = @coppice.SyntaxNode::new_root(green0)
  let items : Array[@coppice.SyntaxNode] = root0.children().collect()

  let ed = @coppice.SyntaxEditor::new(root0)
  ed.replace(
    items[10].first_token().unwrap().to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(id_k, "FIRST")),
  )
  ed.replace(
    items[1990].first_token().unwrap().to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(id_k, "LAST")),
  )
  let green1 = ed.finish()
  assert_true(
    physical_equal(
      green0.child_at(1000).unwrap().as_node().unwrap(),
      green1.child_at(1000).unwrap().as_node().unwrap(),
    ),
  )
  assert_eq(green1.child_at(10).unwrap().as_node().unwrap().text(), "FIRST")
  assert_eq(green1.child_at(1990).unwrap().as_node().unwrap().text(), "LAST")

  let bad = @coppice.SyntaxEditor::new(root0)
  bad.delete(items[5].first_token().unwrap().to_element())
  bad.replace(
    items[5].to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(id_k, "X")),
  )
  assert_true(
    expect_err(() => bad.finish()) is Some(@coppice.OverlappingEdits(_, _)),
  )
}

///|
test "ReuseCursor O(log E) binary search matches brute-force oracle across multi-edits" {
  let root_k = @coppice.SyntaxKind::new(0)
  let item_k = @coppice.SyntaxKind::new(1)
  let id_k = @coppice.SyntaxKind::new(2)
  let b = @coppice.GreenNodeBuilder::new()
  stress_node(b, root_k, () => {
    for _ in 0..<20 {
      stress_node(b, item_k, () => b.token(id_k, "abcd"))
    }
  })
  let green0 = b.finish()
  let edits : Array[@coppice.TextEdit] = [
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(4),
        @coppice.TextSize::from_int(6),
      ),
      "XYZ12",
    ),
    @coppice.TextEdit::new(
      @coppice.TextRange::empty(@coppice.TextSize::from_int(20)),
      "INS",
    ),
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(40),
        @coppice.TextSize::from_int(48),
      ),
      "",
    ),
    @coppice.TextEdit::new(
      @coppice.TextRange::new(
        @coppice.TextSize::from_int(70),
        @coppice.TextSize::from_int(74),
      ),
      "Q",
    ),
  ]
  let new_len = @coppice.apply_edits(green0.text(), edits).length()

  fn oracle_old_offset(
    edits : Array[@coppice.TextEdit],
    no : Int32,
    strict : Bool,
    old_len : Int32,
  ) -> @coppice.TextSize? {
    let mut delta = 0
    for e in edits {
      let os = e.range.start().to_int()
      let oe = e.range.end().to_int()
      let ns = os + delta
      let rl = e.replacement.length()
      let ne = ns + rl
      delta += rl - (oe - os)
      if no < ns {
        let prev_delta = delta - (rl - (oe - os))
        let old_off = no - prev_delta
        return if old_off >= 0 && old_off <= old_len {
          Some(@coppice.TextSize::from_int(old_off))
        } else {
          None
        }
      }
      if no < ne || (strict && no == ns && ns == ne) || (strict && no == ne) {
        return None
      }
    }
    let old_off = no - delta
    if old_off >= 0 && old_off <= old_len {
      Some(@coppice.TextSize::from_int(old_off))
    } else {
      None
    }
  }

  let rc_strict = @coppice.ReuseCursor::new(green0, edits, strict_boundary=true)
  let rc_lax = @coppice.ReuseCursor::new(green0, edits, strict_boundary=false)
  for no in 0..<=new_len {
    let ts = @coppice.TextSize::from_int(no)
    assert_eq(
      rc_strict.old_offset_of(ts),
      oracle_old_offset(edits, no, true, 80),
    )
    assert_eq(rc_lax.old_offset_of(ts), oracle_old_offset(edits, no, false, 80))
  }
}
