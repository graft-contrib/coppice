///|
fn mk_field(name : String, ty : @elab.Ty) -> @elab.FieldView {
  {
    name,
    ty,
    mutable: false,
    vis: Pub,
    attrs: [],
    doc: "",
    span: @elab.Span::empty(),
  }
}

///|
fn mk_struct(
  name : String,
  fields : Array[@elab.FieldView],
  is_pub~ : Bool = true,
) -> @elab.DeclView {
  @elab.DeclView::Struct({
    name,
    pkg: "demo",
    vis: if is_pub {
      Pub
    } else {
      Private
    },
    type_params: [],
    fields,
    attrs: [],
    doc: "",
    span: @elab.Span::empty(),
  })
}

///|
fn mk_enum(
  name : String,
  variants : Array[(String, Array[@elab.Ty])],
  is_pub~ : Bool = true,
) -> @elab.DeclView {
  let vs : Array[@elab.VariantView] = variants.map(fn(v) {
    let (vname, tys) = v
    let fields : Array[@elab.VariantFieldView] = tys.map(fn(ty) {
      { label: None, ty, mutable: false, span: @elab.Span::empty(), }
    })
    {
      name: vname,
      fields,
      tag: None,
      attrs: [],
      doc: "",
      span: @elab.Span::empty(),
    }
  })
  @elab.DeclView::Enum({
    name,
    pkg: "demo",
    vis: if is_pub {
      Pub
    } else {
      Private
    },
    is_error: false,
    type_params: [],
    variants: vs,
    attrs: [],
    doc: "",
    span: @elab.Span::empty(),
  })
}

///|
fn node_ty(pkg~ : String = "coppice") -> @elab.Ty {
  @elab.Ty::Named(@elab.TypeRef::new(pkg, "SyntaxNode"), [])
}

///|
fn token_ty(pkg~ : String = "coppice") -> @elab.Ty {
  @elab.Ty::Named(@elab.TypeRef::new(pkg, "SyntaxToken"), [])
}

///|
fn node_field(ty~ : @elab.Ty = node_ty()) -> Array[@elab.FieldView] {
  [mk_field("syntax", ty)]
}

///|
fn token_field(ty~ : @elab.Ty = token_ty()) -> Array[@elab.FieldView] {
  [mk_field("syntax", ty)]
}

///|
struct RunOut {
  res : Result[String, @elab.Diag]
  hovers : Array[@elab.HoverTip]
  semtoks : Array[@elab.SemanticToken]
}

///|
fn run_attr(
  f : (@elab.DeclCtx, @elab.DeclSite) -> @elab.DeclOut raise @elab.ElabFail,
  target : @elab.DeclView,
  raw_body~ : String = "",
  macro_alias~ : String = "coppice",
) -> RunOut {
  let hovers : Array[@elab.HoverTip] = []
  let semtoks : Array[@elab.SemanticToken] = []
  let ctx = @elab.DeclCtx::mock(pkg_name="demo", hovers~, semtoks~)
  let span = @elab.Span::new(Empty, 0, raw_body.length())
  let site = @elab.DeclSite::Attr(
    macro_alias~,
    name="",
    target~,
    args=@elab.Syntax::from_raw(raw_body, kind=AttrArgs, span~),
    span~,
  )
  let res = try {
    let out = f(ctx, site)
    let code = match out {
      Items(items~, ..) | Replace(items) => items.render_debug()
    }
    Ok(code)
  } catch {
    @elab.ElabFail::Failed(d) => Err(d)
    @elab.ElabFail::Postponed(_, _, sp, reason) =>
      Err(@elab.Diag::error("postponed: \{reason}", span=sp))
    @elab.ElabFail::StaleHandle(msg) =>
      Err(@elab.Diag::error("stale: \{msg}", span~))
    @elab.ElabFail::PostponedType(_, sp, reason) =>
      Err(@elab.Diag::error("postponed type: \{reason}", span=sp))
    @elab.ElabFail::PostponedMeta(_, _, _, sp, reason) =>
      Err(@elab.Diag::error("postponed meta: \{reason}", span=sp))
  }
  { res, hovers, semtoks, }
}

///|
test "syntax_kinds defaults to aborting on out-of-range raw kind" {
  let out = run_attr(
    @plugin.elab_syntax_kinds,
    mk_enum("ExprKind", [("Root", []), ("Ident", []), ("Num", [])]),
  )
  guard out.res is Ok(code) else { fail("expected Ok") }
  assert_true(code.contains("pub fn ExprKind::to_raw"))
  assert_true(code.contains("pub fn ExprKind::from_raw"))
  assert_true(code.contains("pub fn ExprKind::kind_name"))
  assert_true(code.contains("pub impl @coppice.Language for ExprKind"))
  assert_true(
    code.contains(
      "abort(\"invalid ExprKind SyntaxKind(\" + raw.raw().to_string() + \")\")",
    ),
  )
  assert_false(code.contains("unwrap_or("))
}

///|
test "syntax_kinds emits unwrap_or when fallback variant is provided" {
  let out = run_attr(
    @plugin.elab_syntax_kinds,
    mk_enum("ExprKind", [("Root", []), ("Ident", []), ("Error", [])]),
    raw_body="fallback=\"Error\"",
  )
  guard out.res is Ok(code) else { fail("expected Ok") }
  assert_true(
    code.contains("ExprKind::from_raw(raw).unwrap_or(ExprKind::Error)"),
  )
  assert_false(code.contains("abort("))
}

///|
test "syntax_kinds rejects invalid fallback, empty enum, and payload variants" {
  let raw_fb = "fallback=\"Missing\""
  let fb_out = run_attr(
    @plugin.elab_syntax_kinds,
    mk_enum("ExprKind", [("Root", []), ("Ident", [])]),
    raw_body=raw_fb,
  )
  guard fb_out.res is Err(fb_d) else { fail("expected Err") }
  assert_true(fb_d.message.contains("unknown fallback variant"))
  assert_eq(
    raw_fb.clamped_view(start=fb_d.span.start, end=fb_d.span.end).to_owned(),
    "\"Missing\"",
  )

  let payload_out = run_attr(
    @plugin.elab_syntax_kinds,
    mk_enum("BadKind", [("WithPayload", [Prim(Int)])]),
  )
  assert_true(payload_out.res is Err(_))

  let empty_out = run_attr(@plugin.elab_syntax_kinds, mk_enum("EmptyKind", []))
  assert_true(empty_out.res is Err(_))
}

///|
test "ast_node generates deduplicated impls, FromSyntax, children, list_children, and tokens" {
  let out = run_attr(
    @plugin.elab_ast_node,
    mk_struct("BinaryExpr", node_field()),
    raw_body="kind=\"k_bin\", children=\"lhs:AtomExpr;rhs:AtomExpr\", list_children=\"args:ArgNode\", tokens=\"op:k_plus\", from_syntax=true",
  )
  guard out.res is Ok(code) else { fail("expected Ok") }
  assert_true(code.contains("kind == (k_bin)"))
  assert_true(code.contains("if node.kind() == (k_bin)"))
  assert_true(code.contains("BinaryExpr::cast(node)"))
  assert_true(code.contains("self.syntax()"))
  assert_true(code.contains("pub impl @typed.FromSyntax for BinaryExpr"))
  assert_true(code.contains("k == (k_bin)"))
  assert_true(code.contains("pub fn BinaryExpr::lhs"))
  assert_true(code.contains("@coppice.ast_child(self.syntax)"))
  assert_true(code.contains("pub fn BinaryExpr::rhs"))
  assert_true(
    code.contains(
      "for ch in (@coppice.ast_children(self.syntax) : Iter[AtomExpr])",
    ),
  )
  assert_true(code.contains("if seen == 1"))
  assert_true(code.contains("pub fn BinaryExpr::args"))
  assert_true(code.contains("pub fn BinaryExpr::op_text"))
}

///|
test "ast_node hoists token target expression when nth > 0 and parenthesizes kind expressions" {
  let out = run_attr(
    @plugin.elab_ast_node,
    mk_struct("AssignExpr", node_field(ty=node_ty(pkg=""))),
    raw_body="kind=\"a + b\", tokens=\"lhs:k_ident + 1;rhs:k_ident + 1\"",
  )
  guard out.res is Ok(code) else { fail("expected Ok") }
  assert_true(code.contains("kind == (a + b)"))
  assert_true(code.contains("self.syntax.first_token_of_kind(k_ident + 1)"))
  assert_true(code.contains("let target = (k_ident + 1)"))
  assert_true(code.contains("if tok.kind() == target"))
  assert_true(code.contains("if seen == 1"))
}

///|
test "ast_token generates deduplicated AstToken impl, helpers, and IDE metadata" {
  let out = run_attr(
    @plugin.elab_ast_token,
    mk_struct("IdentTok", token_field()),
    raw_body="kind=\"k_ident\"",
  )
  guard out.res is Ok(code) else { fail("expected Ok") }
  assert_true(code.contains("pub impl @coppice.AstToken for IdentTok"))
  assert_true(code.contains("kind == (k_ident)"))
  assert_true(code.contains("IdentTok::cast(tok)"))
  assert_true(code.contains("self.syntax()"))
  assert_true(code.contains("pub fn IdentTok::cast("))
  assert_true(code.contains("pub fn IdentTok::syntax("))
  assert_true(code.contains("pub fn IdentTok::text("))
  assert_true(code.contains("pub fn IdentTok::text_range("))
  assert_eq(out.semtoks.length(), 2)
  assert_eq(out.hovers.length(), 1)
  assert_true(out.hovers[0].markdown.contains("kind"))
}

///|
test "ast_node and ast_token validate syntax field name, count, and structured Ty" {
  let wrong_name = mk_struct("NoSyntax", [mk_field("other", node_ty())])
  assert_true(
    run_attr(@plugin.elab_ast_node, wrong_name, raw_body="kind=\"k_x\"").res
    is Err(_),
  )
  assert_true(
    run_attr(@plugin.elab_ast_token, wrong_name, raw_body="kind=\"k_x\"").res
    is Err(_),
  )

  let extra_fields = mk_struct("ExtraField", [
    mk_field("syntax", node_ty()),
    mk_field("extra", Prim(Int)),
  ])
  assert_true(
    run_attr(@plugin.elab_ast_node, extra_fields, raw_body="kind=\"k_x\"").res
    is Err(_),
  )
  assert_true(
    run_attr(@plugin.elab_ast_token, extra_fields, raw_body="kind=\"k_x\"").res
    is Err(_),
  )

  assert_true(
    run_attr(
      @plugin.elab_ast_node,
      mk_struct("BadNode", token_field()),
      raw_body="kind=\"k_x\"",
    ).res
    is Err(_),
  )
  assert_true(
    run_attr(
      @plugin.elab_ast_token,
      mk_struct("BadTok", node_field()),
      raw_body="kind=\"k_x\"",
    ).res
    is Err(_),
  )

  let fake_suffix = @elab.Ty::Named(@elab.TypeRef::new("", "MySyntaxNode"), [])
  assert_true(
    run_attr(
      @plugin.elab_ast_node,
      mk_struct("FakeNode", node_field(ty=fake_suffix)),
      raw_body="kind=\"k_x\"",
    ).res
    is Err(_),
  )

  assert_true(
    run_attr(
      @plugin.elab_ast_node,
      mk_struct("OptNode", node_field(ty=Option(node_ty()))),
      raw_body="kind=\"k_x\"",
    ).res
    is Err(_),
  )

  assert_true(
    run_attr(
      @plugin.elab_ast_node,
      mk_struct(
        "ArrNode",
        node_field(
          ty=@elab.Ty::Named(@elab.TypeRef::new("", "Array"), [node_ty()]),
        ),
      ),
      raw_body="kind=\"k_x\"",
    ).res
    is Err(_),
  )

  assert_true(
    run_attr(
      @plugin.elab_ast_node,
      mk_struct(
        "CanonNode",
        node_field(ty=node_ty(pkg="graft-contrib/coppice")),
      ),
      raw_body="kind=\"k_x\"",
    ).res
    is Ok(_),
  )
  assert_true(
    run_attr(
      @plugin.elab_ast_token,
      mk_struct(
        "CanonTok",
        token_field(ty=token_ty(pkg="graft-contrib/coppice")),
      ),
      raw_body="kind=\"k_x\"",
    ).res
    is Ok(_),
  )
  assert_true(
    run_attr(
      @plugin.elab_ast_token,
      mk_struct("BareTok", token_field(ty=token_ty(pkg=""))),
      raw_body="kind=\"k_x\"",
    ).res
    is Ok(_),
  )
}

///|
test "ast_node and ast_token reject missing or whitespace-only kind" {
  assert_true(
    run_attr(@plugin.elab_ast_node, mk_struct("NoKind", node_field())).res
    is Err(_),
  )
  assert_true(
    run_attr(@plugin.elab_ast_token, mk_struct("NoKind", token_field())).res
    is Err(_),
  )

  let ws_node = run_attr(
    @plugin.elab_ast_node,
    mk_struct("WsNode", node_field()),
    raw_body="kind=\"   \"",
  )
  assert_true(ws_node.res is Err(_))

  let ws_tok = run_attr(
    @plugin.elab_ast_token,
    mk_struct("WsTok", token_field()),
    raw_body="kind=\" \t \"",
  )
  assert_true(ws_tok.res is Err(_))
}

///|
test "ast_node rejects invalid method identifiers, keywords, reserved names, and duplicates" {
  let cases = [
    ("kind=\"k_x\", children=\"Lhs:A\"", "invalid method identifier"),
    ("kind=\"k_x\", list_children=\"1st:A\"", "invalid method identifier"),
    ("kind=\"k_x\", tokens=\"_:k_id\"", "invalid method identifier"),
    ("kind=\"k_x\", children=\"match:A\"", "keyword"),
    ("kind=\"k_x\", tokens=\"type:k_id\"", "keyword"),
    ("kind=\"k_x\", children=\"with:A\"", "keyword"),
    ("kind=\"k_x\", tokens=\"syntax:k_id\"", "reserved"),
    (
      "kind=\"k_x\", children=\"lhs:A\", list_children=\"lhs:B\"", "duplicate accessor",
    ),
  ]
  for c in cases {
    let (body, needle) = c
    let out = run_attr(
      @plugin.elab_ast_node,
      mk_struct("BadMeth", node_field()),
      raw_body=body,
    )
    guard out.res is Err(d) else { fail("expected Err for \{body}") }
    assert_true(d.message.contains(needle))
  }
}

///|
test "pkg and typed_pkg reject malformed prefixes and accept empty or @alias" {
  let raw1 = "kind=\"k_x\", pkg=\"coppice\""
  let r1 = run_attr(
    @plugin.elab_ast_node,
    mk_struct("BadPkg", node_field()),
    raw_body=raw1,
  )
  guard r1.res is Err(d1) else { fail("expected Err") }
  assert_eq(
    raw1.clamped_view(start=d1.span.start, end=d1.span.end).to_owned(),
    "\"coppice\"",
  )

  let raw2 = "kind=\"k_x\", from_syntax=true, typed_pkg=\".\""
  let r2 = run_attr(
    @plugin.elab_ast_node,
    mk_struct("BadTypedPkg", node_field()),
    raw_body=raw2,
  )
  guard r2.res is Err(d2) else { fail("expected Err") }
  assert_eq(
    raw2.clamped_view(start=d2.span.start, end=d2.span.end).to_owned(),
    "\".\"",
  )

  assert_true(
    run_attr(
      @plugin.elab_ast_token,
      mk_struct("BadTokPkg", token_field()),
      raw_body="kind=\"k_x\", pkg=\"@123\"",
    ).res
    is Err(_),
  )
  assert_true(
    run_attr(
      @plugin.elab_syntax_kinds,
      mk_enum("BadKindsPkg", [("Root", [])]),
      raw_body="pkg=\"@\"",
    ).res
    is Err(_),
  )

  let empty_pkg_ok = run_attr(
    @plugin.elab_ast_node,
    mk_struct("LocalNode", node_field(ty=node_ty(pkg=""))),
    raw_body="kind=\"k_x\", pkg=\"\", typed_pkg=\"@my_typed.\", from_syntax=true",
  )
  guard empty_pkg_ok.res is Ok(ep_code) else { fail("expected Ok") }
  assert_true(ep_code.contains("pub impl AstNode for LocalNode"))
  assert_true(ep_code.contains("pub impl @my_typed.FromSyntax for LocalNode"))

  let quoted_pkg_ok = run_attr(
    @plugin.elab_ast_node,
    mk_struct("QuotedPkgNode", node_field()),
    raw_body="kind=\"k_x\", pkg=\"@\\\"graft-contrib/coppice\\\"\", typed_pkg=\"@\\\"graft-contrib/coppice/typed\\\".\", from_syntax=true",
  )
  guard quoted_pkg_ok.res is Ok(qp_code) else { fail("expected Ok") }
  assert_true(
    qp_code.contains(
      "pub impl @\"graft-contrib/coppice\".AstNode for QuotedPkgNode",
    ),
  )
  assert_true(
    qp_code.contains(
      "pub impl @\"graft-contrib/coppice/typed\".FromSyntax for QuotedPkgNode",
    ),
  )

  assert_true(
    run_attr(
      @plugin.elab_ast_node,
      mk_struct("BadHyphenPkg", node_field()),
      raw_body="kind=\"k_x\", pkg=\"@graft-contrib/coppice\"",
    ).res
    is Err(_),
  )
  assert_true(
    run_attr(
      @plugin.elab_ast_token,
      mk_struct("EmptyQuotedPkg", token_field()),
      raw_body="kind=\"k_x\", pkg=\"@\\\"\\\"\"",
    ).res
    is Err(_),
  )
}

///|
test "private item declarations omit pub visibility on generated code" {
  let priv_kinds = run_attr(
    @plugin.elab_syntax_kinds,
    mk_enum("PrivKind", [("Root", []), ("Ident", [])], is_pub=false),
  )
  guard priv_kinds.res is Ok(pk_code) else { fail("expected Ok") }
  assert_true(pk_code.contains("fn PrivKind::to_raw("))
  assert_false(pk_code.contains("pub fn"))
  assert_false(pk_code.contains("pub impl"))

  let priv_node = run_attr(
    @plugin.elab_ast_node,
    mk_struct("PrivNode", node_field(), is_pub=false),
    raw_body="kind=\"k_x\", children=\"lhs:A\", tokens=\"op:k_op\", from_syntax=true",
  )
  guard priv_node.res is Ok(pn_code) else { fail("expected Ok") }
  assert_true(pn_code.contains("fn PrivNode::cast("))
  assert_false(pn_code.contains("pub fn"))
  assert_false(pn_code.contains("pub impl"))

  let priv_tok = run_attr(
    @plugin.elab_ast_token,
    mk_struct("PrivTok", token_field(), is_pub=false),
    raw_body="kind=\"k_tok\"",
  )
  guard priv_tok.res is Ok(pt_code) else { fail("expected Ok") }
  assert_true(pt_code.contains("fn PrivTok::cast("))
  assert_false(pt_code.contains("pub fn"))
  assert_false(pt_code.contains("pub impl"))
}

///|
test "diagnostic spans anchor inside offending option value instead of earlier matches" {
  let raw = "kind=\"lhs\", children=\"lhs:A\", list_children=\"lhs:B\""
  let out = run_attr(
    @plugin.elab_ast_node,
    mk_struct("SpanCheck", node_field()),
    raw_body=raw,
  )
  guard out.res is Err(d) else { fail("expected Err") }
  let lc_pos = raw.find("list_children=").unwrap()
  assert_true(d.span.start > lc_pos)
  assert_eq(
    raw.clamped_view(start=d.span.start, end=d.span.end).to_owned(),
    "lhs",
  )
}

///|
test "diagnostics use custom macro_alias prefix and reject unknown options" {
  let r1 = run_attr(
    @plugin.elab_ast_node,
    mk_struct("CustomErr", node_field()),
    raw_body="kind=\"k_x\", children=\"match:A\"",
    macro_alias="cst",
  )
  guard r1.res is Err(d1) else { fail("expected Err") }
  assert_true(d1.message.has_prefix("cst::ast_node"))

  let r2 = run_attr(
    @plugin.elab_ast_token,
    mk_struct("BadOpt", token_field()),
    raw_body="kind=\"k_ident\", bogus=1",
    macro_alias="cst",
  )
  guard r2.res is Err(d2) else { fail("expected Err") }
  assert_true(d2.message.contains("unknown option"))
  assert_true(d2.message.contains("cst::ast_token"))
}
