# coppice/plugin

Compile-time macro plugin for defining syntax kinds and typed AST wrappers on top of `graft-contrib/coppice`.

## Setup

Importing `graft-contrib/coppice` automatically activates `coppice/plugin` via `export_macros = "./plugin"`. To bind a custom alias in `graft.pkg`:

```text
uses {
  "graft-contrib/coppice/plugin" @coppice,
}
```

## Quick Start

```gmbt
#derive(Eq, Debug)
#@coppice.syntax_kinds(fallback="Error")
pub enum ExprKind {
  Root
  LetStmt
  Ident
  IntLit
  Error
}

#derive(Eq, Debug)
#@coppice.ast_node(
  kind="ExprKind::LetStmt.to_raw()",
  tokens="name:ExprKind::Ident.to_raw();value:ExprKind::IntLit.to_raw()",
  from_syntax=true
)
pub struct LetStmt {
  syntax : @coppice.SyntaxNode
}

#derive(Eq, Debug)
#@coppice.ast_token(kind="ExprKind::Ident.to_raw()")
pub struct IdentTok {
  syntax : @coppice.SyntaxToken
}
```

Use the generated accessors directly on any red syntax node:

```gmbt
let stmt = LetStmt::cast(node).unwrap()
let name = stmt.name_text()    // Some("x")
let value = stmt.value_text()  // Some("42")
let ptr = stmt.ptr()           // @coppice.AstPtr[LetStmt]
```

## Macros

- **`#@coppice.syntax_kinds`**: generates `to_raw`, `from_raw`, `kind_name`, and `@coppice.Language` for fieldless enums.
  - `pkg`: package prefix for `coppice` (default `"@coppice"`).
  - `fallback`: variant returned by `Language::kind_from_raw` on out-of-range raw kinds (omitting it aborts on invalid raw kinds).
- **`#@coppice.ast_node`**: generates `@coppice.AstNode`, `cast`, `syntax`, `text_range`, `text`, `ptr`, and typed accessors for wrapper structs holding a single `syntax : SyntaxNode` field.
  - `kind` (required): expression evaluating to `@coppice.SyntaxKind`.
  - `children`: `;`-separated `method:ChildAstType` single-child accessors.
  - `list_children`: `;`-separated `method:ChildAstType` `Iter[ChildAstType]` accessors.
  - `tokens`: `;`-separated `method:kind_expr` accessors (emitting `method()` and `method_text()`).
  - `from_syntax`: boolean (`true` / `false`) to also emit `@typed.FromSyntax`.
  - `pkg` / `typed_pkg`: `@alias` or `@"mod/pkg"` prefixes (or `""` for local scope).
- **`#@coppice.ast_token`**: generates `@coppice.AstToken`, `cast`, `syntax`, `text`, and `text_range` for wrapper structs holding a single `syntax : SyntaxToken` field (`kind`, optional `pkg`).
