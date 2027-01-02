# coppice

English | [简体中文](README.zh-CN.md)

Lossless red-green concrete syntax trees for MoonBit and Graft — with structural interning, batch edits, tree diffing, incremental subtree reuse, and UTF-16/UTF-8/UTF-32 line indices.

## Contents

- [Install](#install)
- [Packages](#packages)
- [Usage](#usage)
  - [Typed Trees & Projection](#typed-trees--projection)
  - [Edits & Diffs](#edits--diffs)
  - [Incremental Reuse](#incremental-reuse)
  - [Line Index](#line-index)
- [Pure MoonBit](#pure-moonbit)

## Install

```bash
moon add graft-contrib/coppice
```

Importing `graft-contrib/coppice` in `moon.pkg` automatically exports `coppice/plugin` macros via `export_macros = "./plugin"`. To bind a custom alias in `graft.pkg`:

```text
uses {
  "graft-contrib/coppice/plugin" @coppice,
}
```

## Packages

| Package | Targets | Contents |
|---|---|---|
| `graft-contrib/coppice` | all | Pure MoonBit core: `GreenNode`, `GreenToken`, `GreenNodeBuilder`, `NodeCache`, `SyntaxNode`, `SyntaxToken`, `SyntaxEditor`, `ReuseCursor`, `LineIndex`, `diff_trees` |
| `coppice/plugin` | all | Compile-time macros: `#@coppice.syntax_kinds`, `#@coppice.ast_node`, `#@coppice.ast_token` |
| `coppice/typed` | all | `SyntaxLang` descriptors, ambient `using`/`given` tree builders, and structural CST projection (`project_row`, `project_struct`) |

## Usage

### Typed Trees & Projection

Define syntax kinds and typed AST wrappers declaratively, build a lossless tree with ambient `GreenNodeBuilder`, and project non-trivia children straight into structs:

```gmbt
#derive(Eq, Debug)
#@coppice.syntax_kinds(fallback="Error")
pub enum ConfigKind {
  File
  Entry
  Key
  Eq
  Value
  Ws
  Error
}

enum ConfigLang {
  ConfigLang
}

impl @typed.SyntaxLang for ConfigLang {
  type Kind = ConfigKind
  fn kind_to_raw(_self, k) { k.to_raw() }
  fn kind_from_raw(_self, raw) { ConfigKind::from_raw(raw) }
  fn is_trivia(_self, k) { k == ConfigKind::Ws }
  fn kind_name(_self, k) { k.kind_name() }
}

#derive(Eq, Debug)
#@coppice.ast_node(
  kind="ConfigKind::Entry.to_raw()",
  tokens="key:ConfigKind::Key.to_raw();value:ConfigKind::Value.to_raw()",
  from_syntax=true
)
pub struct EntryNode {
  syntax : @coppice.SyntaxNode
}

#derive(Eq, Debug)
pub(all) struct EntryRow {
  key : String
  eq : @coppice.SyntaxToken
  value : Int32
}
```

Build the tree and query or project it without losing whitespace or offsets:

```gmbt
let lang : ConfigLang = ConfigLang
given builder : @coppice.GreenNodeBuilder = @coppice.GreenNodeBuilder::new()

@typed.build_node(lang, File, () => {
  @typed.build_node(lang, Entry, () => {
    @typed.emit_token(lang, Key, "port")
    @typed.emit_token(lang, Ws, " ")
    @typed.emit_token(lang, Eq, "=")
    @typed.emit_token(lang, Ws, " ")
    @typed.emit_token(lang, Value, "8080")
  })
})

let root = @coppice.SyntaxNode::new_root(builder.finish())
let entry = EntryNode::cast(root.first_child().unwrap()).unwrap()
let key = entry.key_text()      // Some("port")
let value = entry.value_text()  // Some("8080")

let row : EntryRow = @typed.project_struct[EntryRow](
  entry.syntax(),
  is_trivia=@typed.trivia_pred(lang),
).unwrap()
// row.key == "port", row.eq.text() == "=", row.value == 8080
```

### Edits & Diffs

Apply multiple persistent tree edits atomically with `SyntaxEditor`, or compute minimal text edits between two immutable green trees with `diff_trees`:

```mbt nocheck
let editor = @coppice.SyntaxEditor::new(root)
let port_tok = entry.value().unwrap()
editor.replace(
  port_tok.to_element(),
  @coppice.GreenElement::Token(
    @coppice.GreenToken::new(ConfigKind::Value.to_raw(), "9090"),
  ),
)

let updated_green = editor.finish()
// root.text() == "port = 8080", updated_green.text() == "port = 9090"

let edits = @coppice.diff_trees(root.green(), updated_green)
let patched = @coppice.apply_edits(root.text(), edits) // "port = 9090"
```

### Incremental Reuse

After a text edit, `ReuseCursor` skips untouched subtrees during reparsing while respecting parser lookahead boundaries:

```gmbt
given builder : @coppice.GreenNodeBuilder = @coppice.GreenNodeBuilder::new()
given _reuse : @coppice.ReuseCursor = @coppice.ReuseCursor::new(old_green, edits)

@typed.build_node(lang, File, () => {
  let reused = @typed.reuse_or_build(
    lang,
    @coppice.TextSize::zero(),
    Entry,
    () => {
      // Only runs when the Entry subtree overlaps an edit or lookahead window
      @typed.emit_token(lang, Key, "port")
      @typed.emit_token(lang, Ws, " ")
      @typed.emit_token(lang, Eq, "=")
      @typed.emit_token(lang, Ws, " ")
      @typed.emit_token(lang, Value, "9090")
    },
  )
  let _ = reused
})
```

### Line Index

`LineIndex` maps UTF-16 `TextSize` offsets to 0-based `LineCol` coordinates in `O(log L)`, with UTF-8 and UTF-32 column conversion for language servers:

```mbt nocheck
///|
let src = "host = localhost\nport = 8080"

///|
let idx = @coppice.LineIndex::new(src)

///|
let lines = idx.line_count() // 2

///|
let pos = idx.line_col(@coppice.TextSize::from_int(17)) // LineCol(1, 0)

///|
let back = idx.offset(pos) // Some(TextSize(17))

///|
let utf8_pos = idx.line_col_utf8(@coppice.TextSize::from_int(17), src)
```

## Pure MoonBit

The root `graft-contrib/coppice` package enforces `mbt_compat = "strict"` and works directly in standard `.mbt` with zero Graft dependency:

```mbt nocheck
let k_file = @coppice.SyntaxKind::new(0)
let k_key = @coppice.SyntaxKind::new(1)
let k_val = @coppice.SyntaxKind::new(2)

let b = @coppice.GreenNodeBuilder::new()
b.start_node(k_file)
b.token(k_key, "port=")
b.token(k_val, "8080")
b.finish_node()

let green = b.finish()
let root = @coppice.SyntaxNode::new_root(green)
let val = root.first_token_of_kind(k_val).unwrap()
let edited = val.replace_with(@coppice.GreenToken::new(k_val, "9090"))
// green.text() == "port=8080", edited.text() == "port=9090"
```
