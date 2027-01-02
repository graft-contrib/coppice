# coppice

[English](README.md) | 简体中文

面向 MoonBit 与 Graft 的无损 Red-Green CST 库，支持结构 interning、批量编辑、树 diff、增量复用以及 UTF-16/UTF-8/UTF-32 `LineIndex`。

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

在 `moon.pkg` 中导入 `graft-contrib/coppice` 会通过 `export_macros = "./plugin"` 自动导出 `coppice/plugin` 宏。如需自定义别名，可在 `graft.pkg` 中声明：

```text
uses {
  "graft-contrib/coppice/plugin" @coppice,
}
```

## Packages

| Package | Targets | Contents |
|---|---|---|
| `graft-contrib/coppice` | 全目标 | 纯 MoonBit 核心：`GreenNode`、`GreenToken`、`GreenNodeBuilder`、`NodeCache`、`SyntaxNode`、`SyntaxToken`、`SyntaxEditor`、`ReuseCursor`、`LineIndex`、`diff_trees` |
| `coppice/plugin` | 全目标 | 编译期宏：`#@coppice.syntax_kinds`、`#@coppice.ast_node`、`#@coppice.ast_token` |
| `coppice/typed` | 全目标 | `SyntaxLang` trait、基于 `using`/`given` 的构建辅助与结构化 CST 投影（`project_row`、`project_struct`） |

## Usage

### Typed Trees & Projection

声明式定义 `SyntaxKind` 与 AST 包装，借助环境中的 `GreenNodeBuilder` 构建无损树，并将非 trivia 子节点直接投影到结构体：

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

在不丢失空白与偏移量的前提下构建、查询并投影 CST：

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

使用 `SyntaxEditor` 原子提交多处持久化修改，或使用 `diff_trees` 计算两棵不可变 `GreenNode` 之间的最小 `TextEdit`：

```mbt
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

文本编辑后，`ReuseCursor` 可在增量重解析时跳过未受影响的子树，同时遵守解析器的 lookahead 边界：

```gmbt
given builder : @coppice.GreenNodeBuilder = @coppice.GreenNodeBuilder::new()
given _reuse : @coppice.ReuseCursor = @coppice.ReuseCursor::new(old_green, edits)

@typed.build_node(lang, File, () => {
  let reused = @typed.reuse_or_build(
    lang,
    @coppice.TextSize::zero(),
    Entry,
    () => {
      // 仅当 Entry 子树与编辑区间或 lookahead 窗口重叠时重新解析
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

`LineIndex` 在 `O(log L)` 时间内将 UTF-16 `TextSize` 偏移量映射为从 0 开始的 `LineCol`，并提供面向 LSP 的 UTF-8 / UTF-32 列号换算：

```mbt
let src = "host = localhost\nport = 8080"
let idx = @coppice.LineIndex::new(src)
let lines = idx.line_count()                                 // 2
let pos = idx.line_col(@coppice.TextSize::from_int(17))      // LineCol(1, 0)
let back = idx.offset(pos)                                   // Some(TextSize(17))
let utf8_pos = idx.line_col_utf8(@coppice.TextSize::from_int(17), src)
```

## Pure MoonBit

根包 `graft-contrib/coppice` 启用了 `mbt_compat = "strict"`，可直接在标准 `.mbt` 中使用，零 Graft 依赖：

```mbt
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
