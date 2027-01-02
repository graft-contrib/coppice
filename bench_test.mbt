///|
fn build_bench_tree(
  count : Int32,
  cache : @coppice.NodeCache?,
) -> (@coppice.GreenNode, @coppice.NodeCache) {
  let root_k = @coppice.SyntaxKind::new(0)
  let item_k = @coppice.SyntaxKind::new(1)
  let ident_k = @coppice.SyntaxKind::new(2)
  let ws_k = @coppice.SyntaxKind::new(3)
  let eq_k = @coppice.SyntaxKind::new(4)
  let num_k = @coppice.SyntaxKind::new(5)
  let b = match cache {
    Some(c) => @coppice.GreenNodeBuilder::with_cache(c)
    None => @coppice.GreenNodeBuilder::new()
  }
  b.start_node(root_k)
  for i in 0..<count {
    b.start_node(item_k)
    b.token(ident_k, "k\{i % 32}")
    b.token(eq_k, "=")
    b.token(num_k, "\{i % 16}")
    b.token(ws_k, "\n")
    b.finish_node()
  }
  b.finish_node()
  b.finish_with_cache()
}

///|
fn run_bench_case(
  b : @bench.Bench,
  name : String,
  f : () -> Unit,
) -> Unit raise {
  b.bench(name~, count=1U, f)
  assert_true(!b.dump_summaries().is_empty())
}

///|
test "bench: build 2500-item (10k token) green tree fresh" {
  let b = @bench.Bench()
  run_bench_case(b, "coppice_build_10k_fresh", () => {
    let (g, _) = build_bench_tree(2500, None)
    b.keep(g.text_len().to_int())
  })
}

///|
test "bench: build 2500-item (10k token) green tree cached" {
  let b = @bench.Bench()
  let (_, cache) = build_bench_tree(2500, None)
  run_bench_case(b, "coppice_build_10k_cached", () => {
    let (g, _) = build_bench_tree(2500, Some(cache))
    b.keep(g.text_len().to_int())
  })
}

///|
test "bench: token_at_offset lookup across 2500-item tree" {
  let b = @bench.Bench()
  let (g, _) = build_bench_tree(2500, None)
  let root = @coppice.SyntaxNode::new_root(g)
  let len = root.text_len().to_int()
  run_bench_case(b, "coppice_token_at_offset_100x", () => {
    let mut acc = 0
    for i in 0..<100 {
      let off = @coppice.TextSize::from_int(i * 97 % len)
      match root.token_at_offset(off) {
        @coppice.TokenAtOffset::Single(t) => acc += t.text_len().to_int()
        @coppice.TokenAtOffset::Between(l, _) => acc += l.text_len().to_int()
        @coppice.TokenAtOffset::None => ()
      }
    }
    b.keep(acc)
  })
}

///|
test "bench: persistent replace_with on 2500-item tree" {
  let b = @bench.Bench()
  let (g, _) = build_bench_tree(2500, None)
  let root = @coppice.SyntaxNode::new_root(g)
  let mid = @coppice.TextSize::from_int(root.text_len().to_int() / 2)
  let tok = root.token_at_offset(mid).left_biased().unwrap()
  let repl = @coppice.GreenToken::new(tok.kind(), "999999")
  run_bench_case(b, "coppice_replace_with", () => {
    let updated = tok.replace_with(repl)
    b.keep(updated.text_len().to_int())
  })
}

///|
test "bench: Patience/LCS diff_trees on 2500-item tree with 2 edits" {
  let b = @bench.Bench()
  let (g0, _) = build_bench_tree(2500, None)
  let root0 = @coppice.SyntaxNode::new_root(g0)
  let items : Array[@coppice.SyntaxNode] = root0.children().collect()
  let num_k = @coppice.SyntaxKind::new(5)
  let ed = @coppice.SyntaxEditor::new(root0)
  ed.replace(
    items[10].first_token().unwrap().to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(num_k, "NEW_A")),
  )
  ed.replace(
    items[2400].first_token().unwrap().to_element(),
    @coppice.GreenElement::Token(@coppice.GreenToken::new(num_k, "NEW_B")),
  )
  let g1 = ed.finish()
  run_bench_case(b, "coppice_diff_2500_two_edits", () => {
    let edits = @coppice.diff_trees(g0, g1)
    b.keep(edits.length())
  })
}

///|
test "bench: SyntaxEditor 5 batch edits on 2500-item tree" {
  let b = @bench.Bench()
  let (g0, _) = build_bench_tree(2500, None)
  let root0 = @coppice.SyntaxNode::new_root(g0)
  let items : Array[@coppice.SyntaxNode] = root0.children().collect()
  let num_k = @coppice.SyntaxKind::new(5)
  let repl = @coppice.GreenElement::Token(@coppice.GreenToken::new(num_k, "42"))
  let mut err_seen : @coppice.CoppiceError? = None
  run_bench_case(b, "coppice_syntax_editor_2500", () => {
    let ed = @coppice.SyntaxEditor::new(root0)
    ed.replace(items[5].first_token().unwrap().to_element(), repl)
    ed.replace(items[500].first_token().unwrap().to_element(), repl)
    ed.replace(items[1200].first_token().unwrap().to_element(), repl)
    ed.replace(items[1900].first_token().unwrap().to_element(), repl)
    ed.replace(items[2490].first_token().unwrap().to_element(), repl)
    match (Ok(ed.finish()) catch { e => Err(e) }) {
      Ok(g1) => b.keep(g1.text_len().to_int())
      Err(e) => err_seen = Some(e)
    }
  })
  if err_seen is Some(e) {
    raise e
  }
}

///|
test "bench: SyntaxText::equals_str on 2500-item tree" {
  let b = @bench.Bench()
  let (g0, _) = build_bench_tree(2500, None)
  let root0 = @coppice.SyntaxNode::new_root(g0)
  let text = root0.text()
  let st = root0.syntax_text()
  run_bench_case(b, "coppice_syntax_text_eq", () => {
    b.keep(if st.equals_str(text) { 1 } else { 0 })
  })
}

///|
test "bench: ReuseCursor::try_reuse across 100 edits" {
  let b = @bench.Bench()
  let (g0, _) = build_bench_tree(2500, None)
  let item_k = @coppice.SyntaxKind::new(1)
  let edits : Array[@coppice.TextEdit] = []
  for i in 0..<100 {
    let ch = g0.child_at(i * 20).unwrap()
    let s = ch.rel_offset().to_int()
    edits.push(
      @coppice.TextEdit::new(
        @coppice.TextRange::new(
          @coppice.TextSize::from_int(s),
          @coppice.TextSize::from_int(s + 1),
        ),
        "Z",
      ),
    )
  }
  let rc = @coppice.ReuseCursor::new(g0, edits)
  let probe_len = g0.text_len().to_int()
  run_bench_case(b, "coppice_reuse_cursor_100x", () => {
    let mut hits = 0
    for i in 0..<100 {
      let target = i * 97 % probe_len
      match rc.try_reuse(@coppice.TextSize::from_int(target), item_k) {
        Some(_) => hits += 1
        None => ()
      }
    }
    b.keep(hits)
  })
}
