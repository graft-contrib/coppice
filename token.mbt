///|
/// On-demand Red Tree cursor wrapping an immutable `GreenToken`.
struct SyntaxToken {
  green : GreenToken
  parent : SyntaxNode
  index_in_parent : Int32
  offset : TextSize
}

///|
/// Returns this token's `SyntaxKind`.
pub fn SyntaxToken::kind(self : SyntaxToken) -> SyntaxKind {
  self.green.kind()
}

///|
/// Returns this token's exact source text.
pub fn SyntaxToken::text(self : SyntaxToken) -> String {
  self.green.text()
}

///|
/// Returns this token's UTF-16 length.
pub fn SyntaxToken::text_len(self : SyntaxToken) -> TextSize {
  self.green.text_len()
}

///|
pub impl Show for SyntaxToken with fn output(
  self : SyntaxToken,
  logger : &Logger,
) -> Unit {
  logger.write_string(self.green.text())
}

///|
pub impl Debug for SyntaxToken with fn to_repr(self : SyntaxToken) -> Repr {
  Repr::ctor("SyntaxToken", [
    (Some("kind"), Debug::to_repr(self.kind())),
    (Some("range"), Debug::to_repr(self.text_range())),
    (Some("text"), Debug::to_repr(self.text())),
  ])
}

///|
pub impl Eq for SyntaxToken with fn equal(
  self : SyntaxToken,
  other : SyntaxToken,
) -> Bool {
  if physical_equal(self, other) {
    return true
  }
  self.offset == other.offset &&
  self.index_in_parent == other.index_in_parent &&
  self.green == other.green &&
  (physical_equal(self.parent, other.parent) || self.parent == other.parent)
}

///|
pub impl Hash for SyntaxToken with fn hash_combine(
  self : SyntaxToken,
  hasher : Hasher,
) -> Unit {
  hasher.combine_int(self.offset.to_int())
  hasher.combine_int(self.index_in_parent)
  hasher.combine_uint64(self.green.hash64())
}

///|
fn SyntaxToken::new(
  green : GreenToken,
  parent : SyntaxNode,
  index_in_parent : Int32,
  offset : TextSize,
) -> SyntaxToken {
  { green, parent, index_in_parent, offset, }
}

///|
/// Wraps this token as a `SyntaxElement`.
pub fn SyntaxToken::to_element(self : SyntaxToken) -> SyntaxElement {
  SyntaxElement::Token(self)
}

///|
/// Returns the underlying immutable `GreenToken`.
pub fn SyntaxToken::green(self : SyntaxToken) -> GreenToken {
  self.green
}

///|
/// Returns this token's parent `SyntaxNode`.
pub fn SyntaxToken::parent(self : SyntaxToken) -> SyntaxNode {
  self.parent
}

///|
/// Returns this token's 0-based index inside its parent's child list.
pub fn SyntaxToken::index(self : SyntaxToken) -> Int32 {
  self.index_in_parent
}

///|
/// Returns this token's absolute UTF-16 `TextRange`.
pub fn SyntaxToken::text_range(self : SyntaxToken) -> TextRange {
  TextRange::at(self.offset, self.green.text_len())
}

///|
/// Returns the next sibling node or token in `O(1)`.
pub fn SyntaxToken::next_sibling_or_token(self : SyntaxToken) -> SyntaxElement? {
  self.parent.child_at(self.index_in_parent + 1)
}

///|
/// Returns the previous sibling node or token in `O(1)`.
pub fn SyntaxToken::prev_sibling_or_token(self : SyntaxToken) -> SyntaxElement? {
  self.parent.child_at(self.index_in_parent - 1)
}

///|
/// Returns the next leaf token in document order.
pub fn SyntaxToken::next_token(self : SyntaxToken) -> SyntaxToken? {
  next_leaf_token_from(SyntaxElement::Token(self), None)
}

///|
/// Returns the previous leaf token in document order.
pub fn SyntaxToken::prev_token(self : SyntaxToken) -> SyntaxToken? {
  prev_leaf_token_from(SyntaxElement::Token(self), None)
}

///|
/// Returns the nearest ancestor (excluding `self`) matching `kind`.
pub fn SyntaxNode::parent_of_kind(
  self : SyntaxNode,
  kind : SyntaxKind,
) -> SyntaxNode? {
  let mut curr = self.parent
  for ;; {
    match curr {
      None => return None
      Some(p) => if p.kind() == kind { return Some(p) } else { curr = p.parent }
    }
  }
}

///|
/// Returns a lazy zero-allocation `SyntaxText` view over this node's text.
pub fn SyntaxNode::syntax_text(self : SyntaxNode) -> SyntaxText {
  { node: self, }
}

///|
/// Lazy zero-allocation view over the concatenated leaf tokens of a `SyntaxNode`.
struct SyntaxText {
  node : SyntaxNode
}

///|
/// Returns the UTF-16 length of this text view.
pub fn SyntaxText::length(self : SyntaxText) -> TextSize {
  self.node.text_len()
}

///|
/// Returns `true` if this text view is empty.
pub fn SyntaxText::is_empty(self : SyntaxText) -> Bool {
  self.node.text_len().is_zero()
}

///|
priv struct GreenCursorFrame {
  node : GreenNode
  idx : Int32
}

///|
priv struct GreenTokenCursor {
  stack : Array[GreenCursorFrame]
}

///|
fn GreenTokenCursor::new(root : GreenNode) -> GreenTokenCursor {
  { stack: [{ node: root, idx: 0, }], }
}

///|
fn GreenTokenCursor::next(self : GreenTokenCursor) -> GreenToken? {
  while !self.stack.is_empty() {
    let top = self.stack.length() - 1
    let frame = self.stack[top]
    if frame.idx >= frame.node.children_count() {
      let _ = self.stack.pop()
      continue
    }
    self.stack[top] = { node: frame.node, idx: frame.idx + 1, }
    match frame.node.child_at(frame.idx) {
      Some(GreenChild::Token(token~, ..)) => return Some(token)
      Some(GreenChild::Node(node=child, ..)) =>
        self.stack.push({ node: child, idx: 0, })
      None => ()
    }
  }
  None
}

///|
/// Invokes `f` on each leaf token's text chunk in document order without
/// allocating Red Tree nodes or escaping `self`.
pub fn SyntaxText::for_each_chunk(
  self : SyntaxText,
  f : (String) -> Unit,
) -> Unit {
  let cursor = GreenTokenCursor::new(self.node.green())
  while cursor.next() is Some(tok) {
    f(tok.text())
  }
}

///|
/// Materializes this text view into an owned `String`.
pub fn SyntaxText::to_string(self : SyntaxText) -> String {
  self.node.text()
}

///|
/// Compares this text view against `target` without allocating a `String`
/// or Red Tree nodes.
pub fn SyntaxText::equals_str(self : SyntaxText, target : String) -> Bool {
  let tlen = target.length()
  if self.node.text_len().to_int() != tlen {
    return false
  }
  if tlen == 0 {
    return true
  }
  let mut pos = 0
  let cursor = GreenTokenCursor::new(self.node.green())
  while cursor.next() is Some(tok) {
    let chunk = tok.text()
    let clen = chunk.length()
    if clen == 0 {
      continue
    }
    if pos + clen > tlen {
      return false
    }
    for i in 0..<clen {
      if chunk.code_unit_at(i) != target.code_unit_at(pos + i) {
        return false
      }
    }
    pos += clen
  }
  pos == tlen
}

///|
/// Returns `true` if any leaf token in this view contains `ch`, short-circuiting
/// immediately on the first match.
pub fn SyntaxText::contains_char(self : SyntaxText, ch : Char) -> Bool {
  let cursor = GreenTokenCursor::new(self.node.green())
  while cursor.next() is Some(tok) {
    if tok.text().contains_char(ch) {
      return true
    }
  }
  false
}

///|
pub impl Show for SyntaxText with fn output(self : SyntaxText, logger : &Logger) -> Unit {
  self.node.green().write_text(logger)
}

///|
pub impl Eq for SyntaxText with fn equal(self : SyntaxText, other : SyntaxText) -> Bool {
  if physical_equal(self.node, other.node) ||
    physical_equal(self.node.green(), other.node.green()) {
    return true
  }
  let total = self.node.text_len().to_int()
  if total != other.node.text_len().to_int() {
    return false
  }
  if total == 0 {
    return true
  }
  let cur_a = GreenTokenCursor::new(self.node.green())
  let cur_b = GreenTokenCursor::new(other.node.green())
  let mut tok_a = cur_a.next()
  let mut tok_b = cur_b.next()
  let mut off_a = 0
  let mut off_b = 0
  for ;; {
    while tok_a is Some(ta) && off_a >= ta.text().length() {
      tok_a = cur_a.next()
      off_a = 0
    }
    while tok_b is Some(tb) && off_b >= tb.text().length() {
      tok_b = cur_b.next()
      off_b = 0
    }
    match (tok_a, tok_b) {
      (None, None) => return true
      (Some(ta), Some(tb)) => {
        let sa = ta.text()
        let sb = tb.text()
        let rem_a = sa.length() - off_a
        let rem_b = sb.length() - off_b
        let step = if rem_a < rem_b { rem_a } else { rem_b }
        for i in 0..<step {
          if sa.code_unit_at(off_a + i) != sb.code_unit_at(off_b + i) {
            return false
          }
        }
        off_a += step
        off_b += step
      }
      _ => return false
    }
  }
}

///|
pub impl Debug for SyntaxText with fn to_repr(self : SyntaxText) -> Repr {
  Debug::to_repr(self.to_string())
}

///|
/// Walks up parent links and returns the root `SyntaxNode`.
pub fn SyntaxToken::root(self : SyntaxToken) -> SyntaxNode {
  self.parent.root()
}

///|
/// Lazy iterator yielding ancestor `SyntaxNode`s starting with `self.parent()`.
pub fn SyntaxToken::ancestors(self : SyntaxToken) -> Iter[SyntaxNode] {
  self.parent.ancestors()
}

///|
/// Lazy iterator over sibling elements starting with `self` in `dir`.
pub fn SyntaxToken::siblings_with_tokens(
  self : SyntaxToken,
  dir : Direction,
) -> Iter[SyntaxElement] {
  let mut curr : SyntaxElement? = Some(SyntaxElement::Token(self))
  Iter(() => {
    match curr {
      None => None
      Some(el) => {
        curr = match dir {
          Next => el.next_sibling_or_token()
          Prev => el.prev_sibling_or_token()
        }
        Some(el)
      }
    }
  })
}

///|
/// Returns the next leaf token for which `is_trivia(tok.kind())` is `false`.
pub fn SyntaxToken::next_non_trivia_token(
  self : SyntaxToken,
  is_trivia : (SyntaxKind) -> Bool,
) -> SyntaxToken? {
  let mut curr = self.next_token()
  for ;; {
    match curr {
      None => return None
      Some(t) =>
        if is_trivia(t.kind()) {
          curr = t.next_token()
        } else {
          return Some(t)
        }
    }
  }
}

///|
/// Returns the previous leaf token for which `is_trivia(tok.kind())` is `false`.
pub fn SyntaxToken::prev_non_trivia_token(
  self : SyntaxToken,
  is_trivia : (SyntaxKind) -> Bool,
) -> SyntaxToken? {
  let mut curr = self.prev_token()
  for ;; {
    match curr {
      None => return None
      Some(t) =>
        if is_trivia(t.kind()) {
          curr = t.prev_token()
        } else {
          return Some(t)
        }
    }
  }
}

///|
/// Persistently replaces this token with `replacement`, rebuilding only the
/// spine up to the root and returning the new root `GreenNode`.
pub fn SyntaxToken::replace_with(
  self : SyntaxToken,
  replacement : GreenToken,
  cache? : NodeCache,
) -> GreenNode {
  let updated_parent = self.parent.green.replace_child(
    self.index_in_parent,
    GreenElement::Token(replacement),
    cache?,
  )
  self.parent.replace_with(updated_parent, cache?)
}

///|
/// Snapshot-validated lightweight pointer to a `SyntaxNode` that does not retain
/// the tree.
///
/// Identified by `(SyntaxKind, TextRange, root_hash)` where `root_hash` is the
/// 64-bit structural hash (`GreenNode::hash64()`) of the root snapshot.
/// Resolving against a tree whose root hash differs fails closed (`None`)
/// instead of aliasing a node in a mutated or unrelated tree.
#derive(Debug, Eq, Hash, Compare)
struct SyntaxNodePtr {
  kind : SyntaxKind
  range : TextRange
  root_hash : UInt64
}

///|
/// Creates a snapshot-validated `SyntaxNodePtr` pointing at `node`.
pub fn SyntaxNodePtr::new(node : SyntaxNode) -> SyntaxNodePtr {
  {
    kind: node.kind(),
    range: node.text_range(),
    root_hash: node.root().green().hash64(),
  }
}

///|
/// Creates a `SyntaxNodePtr` from explicit `kind`, `range`, and root snapshot
/// structural hash (`GreenNode::hash64()`).
pub fn SyntaxNodePtr::from_parts(
  kind : SyntaxKind,
  range : TextRange,
  root_hash : UInt64,
) -> SyntaxNodePtr {
  { kind, range, root_hash, }
}

///|
/// Returns the target node's `SyntaxKind`.
pub fn SyntaxNodePtr::kind(self : SyntaxNodePtr) -> SyntaxKind {
  self.kind
}

///|
/// Returns the target node's UTF-16 `TextRange`.
pub fn SyntaxNodePtr::text_range(self : SyntaxNodePtr) -> TextRange {
  self.range
}

///|
/// Returns the 64-bit structural hash of the root `GreenNode` snapshot this
/// pointer belongs to.
pub fn SyntaxNodePtr::root_hash(self : SyntaxNodePtr) -> UInt64 {
  self.root_hash
}

///|
priv struct PtrTarget {
  kind : SyntaxKind
  range : TextRange
}

///|
fn find_exact_node_in_subtree(
  node : SyntaxNode,
  target : PtrTarget,
) -> SyntaxNode? {
  if node.kind() == target.kind && node.text_range() == target.range {
    return Some(node)
  }
  let local_start = target.range.start() - node.offset
  match find_child_index_at(node.green, local_start) {
    None => None
    Some(hi_idx) => {
      let mut lo_idx = hi_idx
      while lo_idx > 0 {
        match node.green.child_at(lo_idx - 1) {
          Some(prev) =>
            if prev.rel_offset() + prev.text_len() >= local_start {
              lo_idx -= 1
            } else {
              break
            }
          None => break
        }
      }
      for i in lo_idx..<=hi_idx {
        match node.green.child_at(i) {
          Some(GreenChild::Node(rel_offset~, node=child_green)) => {
            let child_node = SyntaxNode::new_child(
              child_green,
              node,
              i,
              node.offset + rel_offset,
            )
            if child_node.text_range().contains_range(target.range) {
              match find_exact_node_in_subtree(child_node, target) {
                Some(found) => return Some(found)
                None => ()
              }
            }
          }
          _ => ()
        }
      }
      None
    }
  }
}

///|
/// Resolves this pointer against `root`, returning the matching `SyntaxNode`
/// if `root`'s snapshot hash matches `self.root_hash()` and a node exists with
/// the same `kind` and `text_range`.
///
/// Fails closed (`None`) when called against a mutated or unrelated tree whose
/// root structural hash does not match `self.root_hash`.
pub fn SyntaxNodePtr::to_node(
  self : SyntaxNodePtr,
  root : SyntaxNode,
) -> SyntaxNode? {
  if root.root().green().hash64() != self.root_hash {
    return None
  }
  if !root.text_range().contains_range(self.range) {
    return None
  }
  let base = root.covering_node(self.range)
  let mut curr : SyntaxNode? = Some(base)
  let mut top_same_range = base
  for ;; {
    match curr {
      None => break
      Some(n) => {
        if n.kind() == self.kind && n.text_range() == self.range {
          return Some(n)
        }
        if n.text_range() == self.range {
          top_same_range = n
          if physical_equal(n, root) {
            break
          }
          curr = n.parent()
        } else {
          break
        }
      }
    }
  }
  find_exact_node_in_subtree(top_same_range, {
    kind: self.kind,
    range: self.range,
  })
}

///|
/// Strongly-typed AST view wrapping a `SyntaxNode`.
pub(open) trait AstNode {
  fn can_cast(SyntaxKind) -> Bool
  fn cast(SyntaxNode) -> Self?
  fn syntax(Self) -> SyntaxNode
}

///|
/// Strongly-typed token view wrapping a `SyntaxToken`.
pub(open) trait AstToken {
  fn can_cast(SyntaxKind) -> Bool
  fn cast(SyntaxToken) -> Self?
  fn syntax(Self) -> SyntaxToken
}

///|
/// Strongly-typed lightweight pointer to an `AstNode`.
struct AstPtr[N] {
  raw : SyntaxNodePtr
  _marker : N?
}

///|
pub impl[N] Eq for AstPtr[N] with fn equal(self : AstPtr[N], other : AstPtr[N]) -> Bool {
  self.raw == other.raw
}

///|
pub impl[N] Compare for AstPtr[N] with fn compare(
  self : AstPtr[N],
  other : AstPtr[N],
) -> Int32 {
  Compare::compare(self.raw, other.raw)
}

///|
pub impl[N] Hash for AstPtr[N] with fn hash_combine(
  self : AstPtr[N],
  hasher : Hasher,
) -> Unit {
  Hash::hash_combine(self.raw, hasher)
}

///|
pub impl[N] Debug for AstPtr[N] with fn to_repr(self : AstPtr[N]) -> Repr {
  Repr::ctor("AstPtr", [(Some("raw"), Debug::to_repr(self.raw))])
}

///|
/// Creates an `AstPtr` targeting the typed AST node `node`.
pub fn[N : AstNode] AstPtr::new(node : N) -> AstPtr[N] {
  { raw: SyntaxNodePtr::new(node.syntax()), _marker: None, }
}

///|
/// Returns the underlying untyped `SyntaxNodePtr`.
pub fn[N] AstPtr::syntax_node_ptr(self : AstPtr[N]) -> SyntaxNodePtr {
  self.raw
}

///|
/// Resolves this typed pointer against `root`.
pub fn[N : AstNode] AstPtr::to_node(self : AstPtr[N], root : SyntaxNode) -> N? {
  match self.raw.to_node(root) {
    Some(n) => N::cast(n)
    None => None
  }
}

///|
/// Returns the first direct child `SyntaxNode` of `parent` castable to `N`.
pub fn[N : AstNode] ast_child(parent : SyntaxNode) -> N? {
  let count = parent.green.children_count()
  for i in 0..<count {
    match parent.green.child_at(i) {
      Some(GreenChild::Node(rel_offset~, node~)) =>
        if N::can_cast(node.kind()) {
          let child = SyntaxNode::new_child(
            node,
            parent,
            i,
            parent.offset + rel_offset,
          )
          match N::cast(child) {
            Some(ast) => return Some(ast)
            None => ()
          }
        }
      _ => ()
    }
  }
  None
}

///|
/// Lazy iterator over all direct child `SyntaxNode`s of `parent` castable to `N`.
pub fn[N : AstNode] ast_children(parent : SyntaxNode) -> Iter[N] {
  let mut i = 0
  let count = parent.green.children_count()
  Iter(() => {
    while i < count {
      let idx = i
      i += 1
      match parent.green.child_at(idx) {
        Some(GreenChild::Node(rel_offset~, node~)) =>
          if N::can_cast(node.kind()) {
            let child = SyntaxNode::new_child(
              node,
              parent,
              idx,
              parent.offset + rel_offset,
            )
            match N::cast(child) {
              Some(ast) => return Some(ast)
              None => ()
            }
          }
        _ => ()
      }
    }
    None
  })
}

///|
/// Returns the first direct child `SyntaxToken` of `parent` castable to `T`.
pub fn[T : AstToken] ast_token(parent : SyntaxNode) -> T? {
  let count = parent.green.children_count()
  for i in 0..<count {
    match parent.green.child_at(i) {
      Some(GreenChild::Token(rel_offset~, token~)) =>
        if T::can_cast(token.kind()) {
          let tok = SyntaxToken::new(
            token,
            parent,
            i,
            parent.offset + rel_offset,
          )
          match T::cast(tok) {
            Some(ast) => return Some(ast)
            None => ()
          }
        }
      _ => ()
    }
  }
  None
}

///|
/// Returns the nearest ancestor `SyntaxNode` (including `node` itself) castable to `N`.
pub fn[N : AstNode] ast_ancestor(node : SyntaxNode) -> N? {
  let mut curr : SyntaxNode? = Some(node)
  for ;; {
    match curr {
      None => return None
      Some(n) => {
        if N::can_cast(n.kind()) {
          match N::cast(n) {
            Some(ast) => return Some(ast)
            None => ()
          }
        }
        curr = n.parent()
      }
    }
  }
}
