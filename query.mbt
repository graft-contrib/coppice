///|
/// Binary searches `node`'s direct children for the last child whose
/// `rel_offset <= rel`.
fn find_child_index_at(node : GreenNode, rel : TextSize) -> Int32? {
  let count = node.children_count()
  if count == 0 {
    return None
  }
  let mut lo = 0
  let mut hi = count
  while lo + 1 < hi {
    let mid = lo + (hi - lo) / 2
    match node.child_at(mid) {
      Some(ch) => if ch.rel_offset() <= rel { lo = mid } else { hi = mid }
      None => break
    }
  }
  Some(lo)
}

///|
fn prev_leaf_token_from(
  elem : SyntaxElement,
  stop_root : SyntaxNode?,
) -> SyntaxToken? {
  let mut curr : SyntaxElement? = Some(elem)
  for ;; {
    match curr {
      None => return None
      Some(e) => {
        match (e, stop_root) {
          (SyntaxElement::Node(n), Some(sr)) =>
            if physical_equal(n, sr) {
              return None
            }
          _ => ()
        }
        match e.prev_sibling_or_token() {
          Some(SyntaxElement::Token(t)) => return Some(t)
          Some(SyntaxElement::Node(n)) =>
            match n.last_leaf_token() {
              Some(t) => return Some(t)
              None => curr = Some(SyntaxElement::Node(n))
            }
          None =>
            match e.parent() {
              Some(p) => {
                match stop_root {
                  Some(sr) => if physical_equal(p, sr) { return None }
                  None => ()
                }
                curr = Some(SyntaxElement::Node(p))
              }
              None => return None
            }
        }
      }
    }
  }
}

///|
fn next_leaf_token_from(
  elem : SyntaxElement,
  stop_root : SyntaxNode?,
) -> SyntaxToken? {
  let mut curr : SyntaxElement? = Some(elem)
  for ;; {
    match curr {
      None => return None
      Some(e) => {
        match (e, stop_root) {
          (SyntaxElement::Node(n), Some(sr)) =>
            if physical_equal(n, sr) {
              return None
            }
          _ => ()
        }
        match e.next_sibling_or_token() {
          Some(SyntaxElement::Token(t)) => return Some(t)
          Some(SyntaxElement::Node(n)) =>
            match n.first_leaf_token() {
              Some(t) => return Some(t)
              None => curr = Some(SyntaxElement::Node(n))
            }
          None =>
            match e.parent() {
              Some(p) => {
                match stop_root {
                  Some(sr) => if physical_equal(p, sr) { return None }
                  None => ()
                }
                curr = Some(SyntaxElement::Node(p))
              }
              None => return None
            }
        }
      }
    }
  }
}

///|
/// Finds the token(s) touching UTF-16 `offset` in `O(height * log k)` time.
///
/// - Inside a token -> `Single(tok)`
/// - Exactly at the boundary between two tokens -> `Between(left, right)`
/// - At subtree start/end -> `Single(first_or_last)`
/// - Outside node range or subtree without tokens -> `None`
pub fn SyntaxNode::token_at_offset(
  self : SyntaxNode,
  offset : TextSize,
) -> TokenAtOffset {
  let range = self.text_range()
  if !range.contains_inclusive(offset) {
    return None
  }
  if self.children_count() == 0 {
    return None
  }
  let stop_root : SyntaxNode? = Some(self)
  if offset == range.start() {
    match self.first_leaf_token() {
      None => return None
      Some(first) => {
        if first.text_len().is_zero() {
          if next_leaf_token_from(SyntaxElement::Token(first), stop_root)
            is Some(next) &&
            next.text_range().start() == offset {
            return Between(first, next)
          }
        }
        return Single(first)
      }
    }
  }
  if offset == range.end() {
    match self.last_leaf_token() {
      None => return None
      Some(last) => {
        if last.text_len().is_zero() {
          if prev_leaf_token_from(SyntaxElement::Token(last), stop_root)
            is Some(prev) &&
            prev.text_range().end() == offset {
            return Between(prev, last)
          }
        }
        return Single(last)
      }
    }
  }
  let mut curr = self
  for ;; {
    let local_rel = offset - curr.offset
    match find_child_index_at(curr.green, local_rel) {
      None => return None
      Some(idx) =>
        match curr.child_at(idx) {
          None => return None
          Some(SyntaxElement::Token(tok)) => {
            let tr = tok.text_range()
            if offset == tr.start() {
              match prev_leaf_token_from(SyntaxElement::Token(tok), stop_root) {
                Some(prev) =>
                  if prev.text_range().end() == offset {
                    return Between(prev, tok)
                  } else {
                    return Single(tok)
                  }
                None => return Single(tok)
              }
            } else if offset == tr.end() {
              match next_leaf_token_from(SyntaxElement::Token(tok), stop_root) {
                Some(next) =>
                  if next.text_range().start() == offset {
                    return Between(tok, next)
                  } else {
                    return Single(tok)
                  }
                None => return Single(tok)
              }
            } else {
              return Single(tok)
            }
          }
          Some(SyntaxElement::Node(child_node)) => {
            let cr = child_node.text_range()
            if offset == cr.start() {
              let left = prev_leaf_token_from(
                SyntaxElement::Node(child_node),
                stop_root,
              )
              let right = child_node.first_leaf_token()
              return match (left, right) {
                (Some(l), Some(r)) =>
                  if l.text_range().end() == offset &&
                    r.text_range().start() == offset {
                    Between(l, r)
                  } else {
                    Single(r)
                  }
                (None, Some(r)) => Single(r)
                (Some(l), None) => Single(l)
                (None, None) => None
              }
            } else if offset == cr.end() {
              let left = child_node.last_leaf_token()
              let right = next_leaf_token_from(
                SyntaxElement::Node(child_node),
                stop_root,
              )
              return match (left, right) {
                (Some(l), Some(r)) =>
                  if l.text_range().end() == offset &&
                    r.text_range().start() == offset {
                    Between(l, r)
                  } else {
                    Single(l)
                  }
                (Some(l), None) => Single(l)
                (None, Some(r)) => Single(r)
                (None, None) => None
              }
            } else {
              curr = child_node
            }
          }
        }
    }
  }
}

///|
/// Returns the deepest `SyntaxElement` completely covering `range`.
///
/// When `range` lies outside `self.text_range()`, returns `self`.
/// When an empty `range` sits on a boundary shared by two adjacent children
/// (so neither child uniquely covers it), stops at the enclosing parent node.
pub fn SyntaxNode::covering_element(
  self : SyntaxNode,
  range : TextRange,
) -> SyntaxElement {
  if !self.text_range().contains_range(range) {
    return SyntaxElement::Node(self)
  }
  let mut res = SyntaxElement::Node(self)
  for ;; {
    match res {
      SyntaxElement::Token(_) => return res
      SyntaxElement::Node(n) => {
        let local_rel = range.start() - n.offset
        match find_child_index_at(n.green, local_rel) {
          None => return res
          Some(idx) =>
            match n.child_at(idx) {
              Some(ch) => {
                let cr = ch.text_range()
                if !cr.contains_range(range) {
                  return res
                }
                if range.is_empty() && cr.start() == range.start() && idx > 0 {
                  return res
                }
                res = ch
              }
              None => return res
            }
        }
      }
    }
  }
}

///|
/// Returns the deepest `SyntaxNode` completely covering `range`.
pub fn SyntaxNode::covering_node(
  self : SyntaxNode,
  range : TextRange,
) -> SyntaxNode {
  match self.covering_element(range) {
    SyntaxElement::Node(n) => n
    SyntaxElement::Token(t) => t.parent()
  }
}

///|
/// Persistently replaces `self` with `replacement`, rebuilding only the spine
/// from `self` up to the root and returning the new root `GreenNode`.
pub fn SyntaxNode::replace_with(
  self : SyntaxNode,
  replacement : GreenNode,
  cache? : NodeCache,
) -> GreenNode {
  let mut curr_green = replacement
  let mut curr_node = self
  for ;; {
    match curr_node.parent {
      None => return curr_green
      Some(p) => {
        curr_green = p.green.replace_child(
          curr_node.index_in_parent,
          GreenElement::Node(curr_green),
          cache?,
        )
        curr_node = p
      }
    }
  }
}

///|
/// Persistently splices this node's direct children in `[start, end)` with
/// `replacements` and propagates the change up to the root `GreenNode`.
pub fn SyntaxNode::splice_children(
  self : SyntaxNode,
  start : Int32,
  end : Int32,
  replacements : ArrayView[GreenElement],
  cache? : NodeCache,
) -> GreenNode {
  let updated = self.green.splice_children(start, end, replacements, cache?)
  self.replace_with(updated, cache?)
}

///|
priv struct DumpFrame {
  elem : SyntaxElement
  depth : Int32
}

///|
/// Formats an indented dump of this subtree using `kind_name`.
pub fn SyntaxNode::debug_dump(
  self : SyntaxNode,
  kind_name : (SyntaxKind) -> String,
) -> String {
  let out = StringBuilder()
  let stack : Array[DumpFrame] = [
    { elem: SyntaxElement::Node(self), depth: 0, },
  ]
  while stack.pop() is Some(frame) {
    for _ in 0..<frame.depth {
      out.write_string("  ")
    }
    match frame.elem {
      SyntaxElement::Token(t) =>
        out.write_string(
          "\{kind_name(t.kind())}@\{t.text_range()} \{Debug::to_repr(t.text())}\n",
        )
      SyntaxElement::Node(n) => {
        out.write_string("\{kind_name(n.kind())}@\{n.text_range()}\n")
        let mut i = n.children_count() - 1
        while i >= 0 {
          match n.child_at(i) {
            Some(ch) => stack.push({ elem: ch, depth: frame.depth + 1, })
            None => ()
          }
          i -= 1
        }
      }
    }
  }
  out.to_string()
}
