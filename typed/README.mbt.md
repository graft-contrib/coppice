# coppice/typed

Typed language descriptors, ambient tree builders, and structural CST projection on top of `graft-contrib/coppice`.

## Contents

- [Setup](#setup)
- [Quick Start](#quick-start)
- [Projection](#projection)
- [Incremental Reuse](#incremental-reuse)

## Setup

Import `graft-contrib/coppice` and `graft-contrib/coppice/typed` in `moon.pkg` (macros from `coppice/plugin` are exported automatically via `export_macros = "./plugin"`). To bind a custom alias in `graft.pkg`:

```text
uses {
  "graft-contrib/coppice/plugin" @coppice,
}
```

## Quick Start

Implement `SyntaxLang` once to unlock typed tree building, trivia trimming, and readable tree dumps:

```gmbt
#derive(Eq, Debug)
#@coppice.syntax_kinds
pub enum AssignKind {
  Root
  Assign
  Ident
  IntLit
  Eq
  Semi
  Ws
}

enum AssignLang {
  AssignLang
}

impl @typed.SyntaxLang for AssignLang {
  type Kind = AssignKind
  fn kind_to_raw(_self, k) { k.to_raw() }
  fn kind_from_raw(_self, raw) { AssignKind::from_raw(raw) }
  fn is_trivia(_self, k) { k == AssignKind::Ws }
  fn kind_name(_self, k) { k.kind_name() }
}
```

Emit nodes and tokens against an ambient `GreenNodeBuilder`:

```gmbt
let lang : AssignLang = AssignLang
given builder : @coppice.GreenNodeBuilder = @coppice.GreenNodeBuilder::new()

@typed.build_node(lang, Root, () => {
  @typed.build_node(lang, Assign, () => {
    @typed.emit_token(lang, Ident, "limit")
    @typed.emit_token(lang, Ws, " ")
    @typed.emit_token(lang, Eq, "=")
    @typed.emit_token(lang, Ws, " ")
    @typed.emit_token(lang, IntLit, "64")
    @typed.emit_token(lang, Semi, ";")
  })
})

let root = @coppice.SyntaxNode::new_root(builder.finish())
let assign = root.first_child().unwrap()
let kind = @typed.typed_kind(lang, assign)  // Some(Assign)
let dump = @typed.debug_dump(lang, root)
```

## Projection

`project_row` and `project_struct` extract non-trivia child prefixes into named tuples or `pub(all)` structs — supporting `FromSyntax` leaves, `Option[U]`, `Array[U]`, and nested named tuples with atomic cursor rollback:

```gmbt
#derive(Eq, Debug)
pub(all) struct AssignRow {
  name : String
  eq : @coppice.SyntaxToken
  value : Int32
  semi : String
}

let is_trivia = @typed.trivia_pred(lang)

let pair = @typed.project_row[
  #(name : String, eq : @coppice.SyntaxToken, value : Int32),
](assign, is_trivia~).unwrap()
// pair.name == "limit", pair.value == 64

let parsed : AssignRow = @typed.project_struct[AssignRow](
  assign,
  is_trivia~,
).unwrap()
// parsed.name == "limit", parsed.eq.text() == "=", parsed.value == 64, parsed.semi == ";"
```

## Incremental Reuse

`reuse_or_build` checks an ambient `ReuseCursor` before descending into a rule, reusing undamaged subtrees verbatim:

```gmbt
given builder : @coppice.GreenNodeBuilder = @coppice.GreenNodeBuilder::new()
given _reuse : @coppice.ReuseCursor = @coppice.ReuseCursor::new(old_green, edits)

@typed.build_node(lang, Root, () => {
  let hit = @typed.reuse_or_build(
    lang,
    @coppice.TextSize::zero(),
    Assign,
    () => {
      @typed.emit_token(lang, Ident, "limit")
      @typed.emit_token(lang, Ws, " ")
      @typed.emit_token(lang, Eq, "=")
      @typed.emit_token(lang, Ws, " ")
      @typed.emit_token(lang, IntLit, "128")
      @typed.emit_token(lang, Semi, ";")
    },
  )
  let _ = hit
})
```
