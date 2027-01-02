///|
/// Event yielded by `SyntaxNode::preorder()`.
#derive(Debug, Eq)
pub enum WalkEvent {
  Enter(SyntaxNode)
  Leave(SyntaxNode)
}

///|
/// Event yielded by `SyntaxNode::preorder_with_tokens()`.
#derive(Debug, Eq)
pub enum ElementWalkEvent {
  Enter(SyntaxElement)
  Leave(SyntaxElement)
}

///|
/// Result of `SyntaxNode::token_at_offset(offset)`.
///
/// Inside a token returns `Single`, on the boundary between two adjacent tokens
/// returns `Between(left, right)`.
#derive(Debug, Eq)
pub enum TokenAtOffset {
  None
  Single(SyntaxToken)
  Between(SyntaxToken, SyntaxToken)
}

///|
/// Returns the token to the left of the offset (or the single covering token).
pub fn TokenAtOffset::left_biased(self : TokenAtOffset) -> SyntaxToken? {
  match self {
    None => None
    Single(t) => Some(t)
    Between(l, _) => Some(l)
  }
}

///|
/// Returns the token to the right of the offset (or the single covering token).
pub fn TokenAtOffset::right_biased(self : TokenAtOffset) -> SyntaxToken? {
  match self {
    None => None
    Single(t) => Some(t)
    Between(_, r) => Some(r)
  }
}

///|
/// Returns `Some(token)` only when the result is an unambiguous `Single(token)`.
pub fn TokenAtOffset::single(self : TokenAtOffset) -> SyntaxToken? {
  match self {
    Single(t) => Some(t)
    None | Between(_, _) => None
  }
}

///|
/// Returns a lazy iterator yielding 0, 1, or 2 tokens touching the offset.
pub fn TokenAtOffset::iter(self : TokenAtOffset) -> Iter[SyntaxToken] {
  let mut step = 0
  Iter(() => {
    match (self, step) {
      (Single(t), 0) => {
        step = 1
        Some(t)
      }
      (Between(l, _), 0) => {
        step = 1
        Some(l)
      }
      (Between(_, r), 1) => {
        step = 2
        Some(r)
      }
      _ => None
    }
  })
}

///|
/// Maps `f` over the zero, one, or two tokens touching the offset.
pub fn[U] TokenAtOffset::map(
  self : TokenAtOffset,
  f : (SyntaxToken) -> U,
) -> (U?, U?) {
  match self {
    None => (None, None)
    Single(t) => (Some(f(t)), None)
    Between(l, r) => (Some(f(l)), Some(f(r)))
  }
}

///|
/// Either a `SyntaxNode` or a `SyntaxToken` in the Red Tree.
#derive(Debug, Eq, Hash)
pub enum SyntaxElement {
  Node(SyntaxNode)
  Token(SyntaxToken)
}

///|
/// Returns the element's `SyntaxKind`.
pub fn SyntaxElement::kind(self : SyntaxElement) -> SyntaxKind {
  match self {
    Node(n) => n.kind()
    Token(t) => t.kind()
  }
}

///|
/// Returns the element's absolute UTF-16 `TextRange`.
pub fn SyntaxElement::text_range(self : SyntaxElement) -> TextRange {
  match self {
    Node(n) => n.text_range()
    Token(t) => t.text_range()
  }
}

///|
/// Returns the element's UTF-16 length.
pub fn SyntaxElement::text_len(self : SyntaxElement) -> TextSize {
  match self {
    Node(n) => n.text_len()
    Token(t) => t.text_len()
  }
}

///|
/// Returns this element's parent `SyntaxNode`, or `None` for the root node.
pub fn SyntaxElement::parent(self : SyntaxElement) -> SyntaxNode? {
  match self {
    Node(n) => n.parent()
    Token(t) => Some(t.parent())
  }
}

///|
/// Returns the inner `SyntaxNode` if this element is a node.
pub fn SyntaxElement::as_node(self : SyntaxElement) -> SyntaxNode? {
  match self {
    Node(n) => Some(n)
    Token(_) => None
  }
}

///|
/// Returns the inner `SyntaxToken` if this element is a token.
pub fn SyntaxElement::as_token(self : SyntaxElement) -> SyntaxToken? {
  match self {
    Token(t) => Some(t)
    Node(_) => None
  }
}

///|
/// Returns the next sibling node or token in `O(1)`.
pub fn SyntaxElement::next_sibling_or_token(
  self : SyntaxElement,
) -> SyntaxElement? {
  match self {
    Node(n) => n.next_sibling_or_token()
    Token(t) => t.next_sibling_or_token()
  }
}

///|
/// Returns the previous sibling node or token in `O(1)`.
pub fn SyntaxElement::prev_sibling_or_token(
  self : SyntaxElement,
) -> SyntaxElement? {
  match self {
    Node(n) => n.prev_sibling_or_token()
    Token(t) => t.prev_sibling_or_token()
  }
}

///|
/// Returns the index of this element within its parent.
pub fn SyntaxElement::index(self : SyntaxElement) -> Int32 {
  match self {
    Node(n) => n.index()
    Token(t) => t.index()
  }
}

///|
/// Walks up parent links and returns the root `SyntaxNode`.
pub fn SyntaxElement::root(self : SyntaxElement) -> SyntaxNode {
  match self {
    Node(n) => n.root()
    Token(t) => t.root()
  }
}

///|
/// Lazy iterator yielding ancestor `SyntaxNode`s (`self` upwards for nodes, `parent` upwards for tokens).
pub fn SyntaxElement::ancestors(self : SyntaxElement) -> Iter[SyntaxNode] {
  match self {
    Node(n) => n.ancestors()
    Token(t) => t.ancestors()
  }
}

///|
/// Returns this element's exact source text.
pub fn SyntaxElement::text(self : SyntaxElement) -> String {
  match self {
    Node(n) => n.text()
    Token(t) => t.text()
  }
}

///|
/// Persistently replaces this element with `replacement`, rebuilding only the
/// spine up to the root and returning the new root `GreenNode`.
///
/// Aborts if `self` is the root `SyntaxNode` and `replacement` is a
/// `GreenElement::Token` (a syntax tree root must always be a `GreenNode`).
pub fn SyntaxElement::replace_with(
  self : SyntaxElement,
  replacement : GreenElement,
  cache? : NodeCache,
) -> GreenNode {
  match self {
    Token(t) => {
      let updated_parent = t
        .parent()
        .green()
        .replace_child(t.index(), replacement, cache?)
      t.parent().replace_with(updated_parent, cache?)
    }
    Node(n) =>
      match n.parent() {
        Some(p) => {
          let updated_parent = p
            .green()
            .replace_child(n.index(), replacement, cache?)
          p.replace_with(updated_parent, cache?)
        }
        None =>
          match replacement {
            GreenElement::Node(new_root) => new_root
            GreenElement::Token(_) =>
              abort("cannot replace root SyntaxNode with a token")
          }
      }
  }
}

///|
pub impl Show for SyntaxElement with fn output(
  self : SyntaxElement,
  logger : &Logger,
) -> Unit {
  match self {
    Node(n) => n.green.write_text(logger)
    Token(t) => logger.write_string(t.text())
  }
}

///|
/// On-demand Red Tree cursor wrapping an immutable `GreenNode` with parent
/// pointer, sibling index, and absolute UTF-16 offset.
struct SyntaxNode {
  green : GreenNode
  parent : SyntaxNode?
  index_in_parent : Int32
  offset : TextSize
}

///|
pub impl Show for SyntaxNode with fn output(self : SyntaxNode, logger : &Logger) -> Unit {
  self.green.write_text(logger)
}

///|
pub impl Debug for SyntaxNode with fn to_repr(self : SyntaxNode) -> Repr {
  Repr::ctor("SyntaxNode", [
    (Some("kind"), Debug::to_repr(self.kind())),
    (Some("range"), Debug::to_repr(self.text_range())),
  ])
}

///|
pub impl Eq for SyntaxNode with fn equal(self : SyntaxNode, other : SyntaxNode) -> Bool {
  if physical_equal(self, other) {
    return true
  }
  if self.offset != other.offset ||
    self.index_in_parent != other.index_in_parent ||
    self.green.hash64() != other.green.hash64() ||
    self.green.kind() != other.green.kind() ||
    self.green.text_len() != other.green.text_len() {
    return false
  }
  let parents_eq = match (self.parent, other.parent) {
    (None, None) => true
    (Some(pa), Some(pb)) => physical_equal(pa, pb) || pa == pb
    _ => false
  }
  if !parents_eq {
    return false
  }
  physical_equal(self.green, other.green) || self.green == other.green
}

///|
pub impl Hash for SyntaxNode with fn hash_combine(
  self : SyntaxNode,
  hasher : Hasher,
) -> Unit {
  hasher.combine_int(self.offset.to_int())
  hasher.combine_int(self.index_in_parent)
  hasher.combine_uint64(self.green.hash64())
}

///|
/// Creates a root `SyntaxNode` positioned at offset `0`.
pub fn SyntaxNode::new_root(green : GreenNode) -> SyntaxNode {
  { green, parent: None, index_in_parent: 0, offset: TextSize::zero(), }
}

///|
fn SyntaxNode::new_child(
  green : GreenNode,
  parent : SyntaxNode,
  index_in_parent : Int32,
  offset : TextSize,
) -> SyntaxNode {
  { green, parent: Some(parent), index_in_parent, offset, }
}

///|
/// Wraps this node as a `SyntaxElement`.
pub fn SyntaxNode::to_element(self : SyntaxNode) -> SyntaxElement {
  SyntaxElement::Node(self)
}

///|
/// Returns this node's `SyntaxKind`.
pub fn SyntaxNode::kind(self : SyntaxNode) -> SyntaxKind {
  self.green.kind()
}

///|
/// Returns the underlying immutable `GreenNode`.
pub fn SyntaxNode::green(self : SyntaxNode) -> GreenNode {
  self.green
}

///|
/// Returns the parent `SyntaxNode`, or `None` if this is the root.
pub fn SyntaxNode::parent(self : SyntaxNode) -> SyntaxNode? {
  self.parent
}

///|
/// Walks up parent links and returns the root `SyntaxNode`.
pub fn SyntaxNode::root(self : SyntaxNode) -> SyntaxNode {
  let mut curr = self
  for ;; {
    match curr.parent {
      Some(p) => curr = p
      None => return curr
    }
  }
}

///|
/// Returns the depth of this node from the root (`0` for root).
pub fn SyntaxNode::depth(self : SyntaxNode) -> Int32 {
  let mut d = 0
  let mut curr = self.parent
  for ;; {
    match curr {
      Some(p) => {
        d += 1
        curr = p.parent
      }
      None => return d
    }
  }
}

///|
/// Returns this node's 0-based index inside its parent's child list.
pub fn SyntaxNode::index(self : SyntaxNode) -> Int32 {
  self.index_in_parent
}

///|
/// Returns this node's absolute UTF-16 `TextRange`.
pub fn SyntaxNode::text_range(self : SyntaxNode) -> TextRange {
  TextRange::at(self.offset, self.green.text_len())
}

///|
/// Returns this node's UTF-16 length.
pub fn SyntaxNode::text_len(self : SyntaxNode) -> TextSize {
  self.green.text_len()
}

///|
/// Returns this node's exact lossless source text.
pub fn SyntaxNode::text(self : SyntaxNode) -> String {
  self.green.text()
}

///|
/// Returns the number of direct children (nodes + tokens).
pub fn SyntaxNode::children_count(self : SyntaxNode) -> Int32 {
  self.green.children_count()
}

///|
/// Returns the direct child at `index`, or `None` if out of bounds.
pub fn SyntaxNode::child_at(self : SyntaxNode, index : Int32) -> SyntaxElement? {
  match self.green.child_at(index) {
    Some(GreenChild::Node(rel_offset~, node~)) =>
      Some(
        SyntaxElement::Node(
          SyntaxNode::new_child(node, self, index, self.offset + rel_offset),
        ),
      )
    Some(GreenChild::Token(rel_offset~, token~)) =>
      Some(
        SyntaxElement::Token(
          SyntaxToken::new(token, self, index, self.offset + rel_offset),
        ),
      )
    None => None
  }
}

///|
/// Returns the first direct child element (node or token) in `O(1)`.
pub fn SyntaxNode::first_child_or_token(self : SyntaxNode) -> SyntaxElement? {
  self.child_at(0)
}

///|
/// Returns the last direct child element (node or token) in `O(1)`.
pub fn SyntaxNode::last_child_or_token(self : SyntaxNode) -> SyntaxElement? {
  let count = self.green.children_count()
  if count == 0 {
    None
  } else {
    self.child_at(count - 1)
  }
}

///|
/// Returns the first direct child `SyntaxNode` without allocating an `Array`.
pub fn SyntaxNode::first_child(self : SyntaxNode) -> SyntaxNode? {
  let count = self.green.children_count()
  for i in 0..<count {
    match self.green.child_at(i) {
      Some(GreenChild::Node(rel_offset~, node~)) =>
        return Some(
          SyntaxNode::new_child(node, self, i, self.offset + rel_offset),
        )
      _ => ()
    }
  }
  None
}

///|
/// Returns the last direct child `SyntaxNode` without allocating an `Array`.
pub fn SyntaxNode::last_child(self : SyntaxNode) -> SyntaxNode? {
  let mut i = self.green.children_count() - 1
  while i >= 0 {
    match self.green.child_at(i) {
      Some(GreenChild::Node(rel_offset~, node~)) =>
        return Some(
          SyntaxNode::new_child(node, self, i, self.offset + rel_offset),
        )
      _ => ()
    }
    i -= 1
  }
  None
}

///|
/// Returns the first direct child `SyntaxNode` with the given `kind`.
pub fn SyntaxNode::first_child_of_kind(
  self : SyntaxNode,
  kind : SyntaxKind,
) -> SyntaxNode? {
  let count = self.green.children_count()
  for i in 0..<count {
    match self.green.child_at(i) {
      Some(GreenChild::Node(rel_offset~, node~)) =>
        if node.kind() == kind {
          return Some(
            SyntaxNode::new_child(node, self, i, self.offset + rel_offset),
          )
        }
      _ => ()
    }
  }
  None
}

///|
/// Returns the first direct child `SyntaxToken` without allocating an `Array`.
pub fn SyntaxNode::first_token(self : SyntaxNode) -> SyntaxToken? {
  let count = self.green.children_count()
  for i in 0..<count {
    match self.green.child_at(i) {
      Some(GreenChild::Token(rel_offset~, token~)) =>
        return Some(SyntaxToken::new(token, self, i, self.offset + rel_offset))
      _ => ()
    }
  }
  None
}

///|
/// Returns the first direct child `SyntaxToken` with the given `kind`.
pub fn SyntaxNode::first_token_of_kind(
  self : SyntaxNode,
  kind : SyntaxKind,
) -> SyntaxToken? {
  let count = self.green.children_count()
  for i in 0..<count {
    match self.green.child_at(i) {
      Some(GreenChild::Token(rel_offset~, token~)) =>
        if token.kind() == kind {
          return Some(
            SyntaxToken::new(token, self, i, self.offset + rel_offset),
          )
        }
      _ => ()
    }
  }
  None
}

///|
/// Returns the last direct child `SyntaxToken` without allocating an `Array`.
pub fn SyntaxNode::last_token(self : SyntaxNode) -> SyntaxToken? {
  let mut i = self.green.children_count() - 1
  while i >= 0 {
    match self.green.child_at(i) {
      Some(GreenChild::Token(rel_offset~, token~)) =>
        return Some(SyntaxToken::new(token, self, i, self.offset + rel_offset))
      _ => ()
    }
    i -= 1
  }
  None
}

///|
/// Returns the next sibling `SyntaxNode` (skipping tokens).
pub fn SyntaxNode::next_sibling(self : SyntaxNode) -> SyntaxNode? {
  match self.parent {
    Some(p) => {
      let count = p.children_count()
      for i in (self.index_in_parent + 1)..<count {
        match p.green.child_at(i) {
          Some(GreenChild::Node(rel_offset~, node~)) =>
            return Some(
              SyntaxNode::new_child(node, p, i, p.offset + rel_offset),
            )
          _ => ()
        }
      }
      None
    }
    None => None
  }
}

///|
/// Returns the previous sibling `SyntaxNode` (skipping tokens).
pub fn SyntaxNode::prev_sibling(self : SyntaxNode) -> SyntaxNode? {
  match self.parent {
    Some(p) => {
      let mut i = self.index_in_parent - 1
      while i >= 0 {
        match p.green.child_at(i) {
          Some(GreenChild::Node(rel_offset~, node~)) =>
            return Some(
              SyntaxNode::new_child(node, p, i, p.offset + rel_offset),
            )
          _ => ()
        }
        i -= 1
      }
      None
    }
    None => None
  }
}

///|
/// Returns the next sibling node matching `kind`.
pub fn SyntaxNode::next_sibling_of_kind(
  self : SyntaxNode,
  kind : SyntaxKind,
) -> SyntaxNode? {
  match self.parent {
    Some(p) => {
      let count = p.children_count()
      for i in (self.index_in_parent + 1)..<count {
        match p.green.child_at(i) {
          Some(GreenChild::Node(rel_offset~, node~)) =>
            if node.kind() == kind {
              return Some(
                SyntaxNode::new_child(node, p, i, p.offset + rel_offset),
              )
            }
          _ => ()
        }
      }
      None
    }
    None => None
  }
}

///|
/// Returns the previous sibling node matching `kind`.
pub fn SyntaxNode::prev_sibling_of_kind(
  self : SyntaxNode,
  kind : SyntaxKind,
) -> SyntaxNode? {
  match self.parent {
    Some(p) => {
      let mut i = self.index_in_parent - 1
      while i >= 0 {
        match p.green.child_at(i) {
          Some(GreenChild::Node(rel_offset~, node~)) =>
            if node.kind() == kind {
              return Some(
                SyntaxNode::new_child(node, p, i, p.offset + rel_offset),
              )
            }
          _ => ()
        }
        i -= 1
      }
      None
    }
    None => None
  }
}

///|
/// Lazy iterator over direct child `SyntaxNode`s.
pub fn SyntaxNode::children(self : SyntaxNode) -> Iter[SyntaxNode] {
  let mut i = 0
  let count = self.green.children_count()
  Iter(() => {
    while i < count {
      let idx = i
      i += 1
      match self.green.child_at(idx) {
        Some(GreenChild::Node(rel_offset~, node~)) =>
          return Some(
            SyntaxNode::new_child(node, self, idx, self.offset + rel_offset),
          )
        _ => ()
      }
    }
    None
  })
}

///|
/// Lazy iterator over direct child `SyntaxNode`s matching `kind`.
pub fn SyntaxNode::children_of_kind(
  self : SyntaxNode,
  kind : SyntaxKind,
) -> Iter[SyntaxNode] {
  let mut i = 0
  let count = self.green.children_count()
  Iter(() => {
    while i < count {
      let idx = i
      i += 1
      match self.green.child_at(idx) {
        Some(GreenChild::Node(rel_offset~, node~)) =>
          if node.kind() == kind {
            return Some(
              SyntaxNode::new_child(node, self, idx, self.offset + rel_offset),
            )
          }
        _ => ()
      }
    }
    None
  })
}

///|
/// Lazy iterator over direct child `SyntaxToken`s.
pub fn SyntaxNode::tokens(self : SyntaxNode) -> Iter[SyntaxToken] {
  let mut i = 0
  let count = self.green.children_count()
  Iter(() => {
    while i < count {
      let idx = i
      i += 1
      match self.green.child_at(idx) {
        Some(GreenChild::Token(rel_offset~, token~)) =>
          return Some(
            SyntaxToken::new(token, self, idx, self.offset + rel_offset),
          )
        _ => ()
      }
    }
    None
  })
}

///|
/// Returns the first leaf `SyntaxToken` inside this subtree, properly skipping
/// empty interior nodes without leaving `self`.
pub fn SyntaxNode::first_leaf_token(self : SyntaxNode) -> SyntaxToken? {
  let mut curr : SyntaxElement? = self.first_child_or_token()
  for ;; {
    match curr {
      None => return None
      Some(SyntaxElement::Token(t)) => return Some(t)
      Some(SyntaxElement::Node(n)) =>
        match n.first_child_or_token() {
          Some(ch) => curr = Some(ch)
          None => {
            let mut cursor : SyntaxNode = n
            let mut next : SyntaxElement? = None
            for ;; {
              match cursor.next_sibling_or_token() {
                Some(sib) => {
                  next = Some(sib)
                  break
                }
                None =>
                  match cursor.parent {
                    Some(p) =>
                      if physical_equal(p, self) {
                        return None
                      } else {
                        cursor = p
                      }
                    None => return None
                  }
              }
            }
            curr = next
          }
        }
    }
  }
}

///|
/// Returns the last leaf `SyntaxToken` inside this subtree, properly skipping
/// empty interior nodes without leaving `self`.
pub fn SyntaxNode::last_leaf_token(self : SyntaxNode) -> SyntaxToken? {
  let mut curr : SyntaxElement? = self.last_child_or_token()
  for ;; {
    match curr {
      None => return None
      Some(SyntaxElement::Token(t)) => return Some(t)
      Some(SyntaxElement::Node(n)) =>
        match n.last_child_or_token() {
          Some(ch) => curr = Some(ch)
          None => {
            let mut cursor : SyntaxNode = n
            let mut prev : SyntaxElement? = None
            for ;; {
              match cursor.prev_sibling_or_token() {
                Some(sib) => {
                  prev = Some(sib)
                  break
                }
                None =>
                  match cursor.parent {
                    Some(p) =>
                      if physical_equal(p, self) {
                        return None
                      } else {
                        cursor = p
                      }
                    None => return None
                  }
              }
            }
            curr = prev
          }
        }
    }
  }
}

///|
/// Lazy iterator over all leaf `SyntaxToken`s inside this subtree in document order.
pub fn SyntaxNode::leaf_tokens(self : SyntaxNode) -> Iter[SyntaxToken] {
  let stop_root : SyntaxNode? = Some(self)
  let mut curr = self.first_leaf_token()
  Iter(() => {
    match curr {
      None => None
      Some(tok) => {
        curr = next_leaf_token_from(SyntaxElement::Token(tok), stop_root)
        Some(tok)
      }
    }
  })
}

///|
/// Returns the first leaf `SyntaxToken` inside this subtree for which
/// `is_trivia(tok.kind())` is `false`.
pub fn SyntaxNode::first_non_trivia_token(
  self : SyntaxNode,
  is_trivia : (SyntaxKind) -> Bool,
) -> SyntaxToken? {
  let stop_root : SyntaxNode? = Some(self)
  let mut curr = self.first_leaf_token()
  for ;; {
    match curr {
      None => return None
      Some(tok) =>
        if is_trivia(tok.kind()) {
          curr = next_leaf_token_from(SyntaxElement::Token(tok), stop_root)
        } else {
          return Some(tok)
        }
    }
  }
}

///|
/// Returns the last leaf `SyntaxToken` inside this subtree for which
/// `is_trivia(tok.kind())` is `false`.
pub fn SyntaxNode::last_non_trivia_token(
  self : SyntaxNode,
  is_trivia : (SyntaxKind) -> Bool,
) -> SyntaxToken? {
  let stop_root : SyntaxNode? = Some(self)
  let mut curr = self.last_leaf_token()
  for ;; {
    match curr {
      None => return None
      Some(tok) =>
        if is_trivia(tok.kind()) {
          curr = prev_leaf_token_from(SyntaxElement::Token(tok), stop_root)
        } else {
          return Some(tok)
        }
    }
  }
}

///|
/// Returns the UTF-16 `TextRange` of this node with leading and trailing trivia
/// tokens excluded, or an empty range at `self.text_range().start()` if this
/// subtree contains no non-trivia tokens.
pub fn SyntaxNode::trimmed_range(
  self : SyntaxNode,
  is_trivia : (SyntaxKind) -> Bool,
) -> TextRange {
  match
    (
      self.first_non_trivia_token(is_trivia),
      self.last_non_trivia_token(is_trivia),
    ) {
    (Some(first), Some(last)) =>
      TextRange::new(first.text_range().start(), last.text_range().end())
    _ => TextRange::empty(self.text_range().start())
  }
}

///|
/// Returns the next sibling node or token in `O(1)`.
pub fn SyntaxNode::next_sibling_or_token(self : SyntaxNode) -> SyntaxElement? {
  match self.parent {
    Some(p) => p.child_at(self.index_in_parent + 1)
    None => None
  }
}

///|
/// Returns the previous sibling node or token in `O(1)`.
pub fn SyntaxNode::prev_sibling_or_token(self : SyntaxNode) -> SyntaxElement? {
  match self.parent {
    Some(p) => p.child_at(self.index_in_parent - 1)
    None => None
  }
}

///|
/// Lazy iterator over all direct children (nodes and tokens).
pub fn SyntaxNode::children_with_tokens(
  self : SyntaxNode,
) -> Iter[SyntaxElement] {
  let mut i = 0
  let count = self.green.children_count()
  Iter(() => {
    if i < count {
      let res = self.child_at(i)
      i += 1
      res
    } else {
      None
    }
  })
}

///|
/// Lazy iterator over sibling `SyntaxNode`s starting with `self` in `dir`.
pub fn SyntaxNode::siblings(
  self : SyntaxNode,
  dir : Direction,
) -> Iter[SyntaxNode] {
  let mut curr : SyntaxNode? = Some(self)
  Iter(() => {
    match curr {
      None => None
      Some(n) => {
        curr = match dir {
          Next => n.next_sibling()
          Prev => n.prev_sibling()
        }
        Some(n)
      }
    }
  })
}

///|
/// Lazy iterator over sibling elements (nodes + tokens) starting with `self` in `dir`.
pub fn SyntaxNode::siblings_with_tokens(
  self : SyntaxNode,
  dir : Direction,
) -> Iter[SyntaxElement] {
  let mut curr : SyntaxElement? = Some(SyntaxElement::Node(self))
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
/// Lazy iterator yielding `self`, `self.parent()`, and so on up to the root.
pub fn SyntaxNode::ancestors(self : SyntaxNode) -> Iter[SyntaxNode] {
  let mut curr : SyntaxNode? = Some(self)
  Iter(() => {
    match curr {
      Some(n) => {
        curr = n.parent
        Some(n)
      }
      None => None
    }
  })
}

///|
/// Lazy preorder traversal emitting `Enter(node)` and `Leave(node)` events.
pub fn SyntaxNode::preorder(self : SyntaxNode) -> Iter[WalkEvent] {
  let root = self
  let mut curr : SyntaxNode? = Some(root)
  let mut leaving = false
  Iter(() => {
    match curr {
      None => None
      Some(node) =>
        if !leaving {
          let ev = WalkEvent::Enter(node)
          match node.first_child() {
            Some(child) => curr = Some(child)
            None => leaving = true
          }
          Some(ev)
        } else {
          let ev = WalkEvent::Leave(node)
          if physical_equal(node, root) {
            curr = None
          } else {
            match node.next_sibling() {
              Some(sib) => {
                curr = Some(sib)
                leaving = false
              }
              None => curr = node.parent
            }
          }
          Some(ev)
        }
    }
  })
}

///|
/// Stackless `O(1)`-memory preorder traversal emitting `Enter`/`Leave` events
/// for both nodes and tokens.
pub fn SyntaxNode::preorder_with_tokens(
  self : SyntaxNode,
) -> Iter[ElementWalkEvent] {
  let root = self
  let mut curr : SyntaxElement? = Some(SyntaxElement::Node(root))
  let mut leaving = false
  Iter(() => {
    match curr {
      None => None
      Some(elem) =>
        if !leaving {
          let ev = ElementWalkEvent::Enter(elem)
          match elem {
            SyntaxElement::Node(node) =>
              match node.first_child_or_token() {
                Some(child) => curr = Some(child)
                None => leaving = true
              }
            SyntaxElement::Token(_) => leaving = true
          }
          Some(ev)
        } else {
          let ev = ElementWalkEvent::Leave(elem)
          let at_root = match elem {
            SyntaxElement::Node(n) => physical_equal(n, root)
            SyntaxElement::Token(_) => false
          }
          if at_root {
            curr = None
          } else {
            match elem.next_sibling_or_token() {
              Some(sib) => {
                curr = Some(sib)
                leaving = false
              }
              None => curr = elem.parent().map(p => SyntaxElement::Node(p))
            }
          }
          Some(ev)
        }
    }
  })
}

///|
/// Lazy preorder iterator over all descendant `SyntaxNode`s (including `self`).
pub fn SyntaxNode::descendants(self : SyntaxNode) -> Iter[SyntaxNode] {
  let events = self.preorder()
  Iter(() => {
    for ;; {
      match events.next() {
        Some(WalkEvent::Enter(n)) => return Some(n)
        Some(WalkEvent::Leave(_)) => ()
        None => return None
      }
    }
  })
}

///|
/// Lazy preorder iterator over all descendant nodes and tokens (including `self`).
pub fn SyntaxNode::descendants_with_tokens(
  self : SyntaxNode,
) -> Iter[SyntaxElement] {
  let events = self.preorder_with_tokens()
  Iter(() => {
    for ;; {
      match events.next() {
        Some(ElementWalkEvent::Enter(el)) => return Some(el)
        Some(ElementWalkEvent::Leave(_)) => ()
        None => return None
      }
    }
  })
}
