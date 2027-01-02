///|
/// Stateful non-trivia child cursor over a single `SyntaxNode` used by
/// `FromSyntax` extractors and `project_row`/`project_struct`.
struct SyntaxCursor {
  elems : Array[@coppice.SyntaxElement]
  mut pos : Int32
}

///|
/// Creates a `SyntaxCursor` scanning direct children of `node`, skipping any
/// element for which `is_trivia(elem.kind())` returns `true`.
pub fn SyntaxCursor::new(
  node : @coppice.SyntaxNode,
  is_trivia~ : (@coppice.SyntaxKind) -> Bool = fn(_) { false },
) -> SyntaxCursor {
  let elems : Array[@coppice.SyntaxElement] = []
  for el in node.children_with_tokens() {
    if !is_trivia(el.kind()) {
      elems.push(el)
    }
  }
  { elems, pos: 0, }
}

///|
/// Returns the current cursor index for speculative backtracking.
pub fn SyntaxCursor::mark(self : SyntaxCursor) -> Int32 {
  self.pos
}

///|
/// Restores the cursor to a previously recorded `mark`. Out-of-bounds marks
/// are ignored so cursor invariants cannot be violated.
pub fn SyntaxCursor::restore(self : SyntaxCursor, mark : Int32) -> Unit {
  if mark >= 0 && mark <= self.elems.length() {
    self.pos = mark
  }
}

///|
/// Returns the number of unconsumed non-trivia children remaining.
pub fn SyntaxCursor::remaining(self : SyntaxCursor) -> Int32 {
  self.elems.length() - self.pos
}

///|
/// Returns `true` when all non-trivia children have been consumed.
pub fn SyntaxCursor::is_exhausted(self : SyntaxCursor) -> Bool {
  self.pos >= self.elems.length()
}

///|
/// Consumes and returns the next child `SyntaxNode` at the current exact cursor
/// position (returning `None` without advancing if the next element is a token).
pub fn SyntaxCursor::take_node(self : SyntaxCursor) -> @coppice.SyntaxNode? {
  if self.pos >= self.elems.length() {
    return None
  }
  match self.elems[self.pos] {
    @coppice.SyntaxElement::Node(n) => {
      self.pos += 1
      Some(n)
    }
    @coppice.SyntaxElement::Token(_) => None
  }
}

///|
/// Consumes and returns the next child `SyntaxNode` matching `pred(node.kind())`.
pub fn SyntaxCursor::take_node_matching(
  self : SyntaxCursor,
  pred : (@coppice.SyntaxKind) -> Bool,
) -> @coppice.SyntaxNode? {
  if self.pos >= self.elems.length() {
    return None
  }
  match self.elems[self.pos] {
    @coppice.SyntaxElement::Node(n) if pred(n.kind()) => {
      self.pos += 1
      Some(n)
    }
    _ => None
  }
}

///|
/// Consumes and returns the next child `SyntaxToken`.
pub fn SyntaxCursor::take_token(self : SyntaxCursor) -> @coppice.SyntaxToken? {
  if self.pos >= self.elems.length() {
    return None
  }
  match self.elems[self.pos] {
    @coppice.SyntaxElement::Token(t) => {
      self.pos += 1
      Some(t)
    }
    @coppice.SyntaxElement::Node(_) => None
  }
}

///|
/// Consumes and returns the next child `SyntaxToken` matching `pred(tok.kind())`.
pub fn SyntaxCursor::take_token_matching(
  self : SyntaxCursor,
  pred : (@coppice.SyntaxKind) -> Bool,
) -> @coppice.SyntaxToken? {
  if self.pos >= self.elems.length() {
    return None
  }
  match self.elems[self.pos] {
    @coppice.SyntaxElement::Token(t) if pred(t.kind()) => {
      self.pos += 1
      Some(t)
    }
    _ => None
  }
}

///|
/// Extraction protocol mapping CST child sequences into strongly-typed AST
/// fields for `project_row` and `project_struct`.
pub(open) trait FromSyntax {
  fn from_syntax(SyntaxCursor) -> Self?
}

///|
pub impl FromSyntax for @coppice.SyntaxNode with fn from_syntax(cursor) {
  cursor.take_node()
}

///|
pub impl FromSyntax for @coppice.SyntaxToken with fn from_syntax(cursor) {
  cursor.take_token()
}

///|
pub impl FromSyntax for String with fn from_syntax(cursor) {
  cursor.take_token().map(fn(t) { t.text() })
}

///|
/// Parses a base-10 signed 32-bit integer token. Leading `+` is rejected
/// because unary `+` is represented as a separate CST operator token.
fn parse_signed_i32(text : String) -> Int32? {
  let len = text.length()
  if len == 0 {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if text.code_unit_at(0) == 0x2D {
    neg = true
    idx = 1
    if len == 1 {
      return None
    }
  }
  let mut acc : Int64 = 0L
  while idx < len {
    let cu = text.code_unit_at(idx).to_int()
    if cu < 0x30 || cu > 0x39 {
      return None
    }
    acc = acc * 10L + (cu - 0x30).to_int64()
    if acc > 2147483648L {
      return None
    }
    idx += 1
  }
  if neg {
    Some((0L - acc).to_int())
  } else if acc > 2147483647L {
    None
  } else {
    Some(acc.to_int())
  }
}

///|
pub impl FromSyntax for Int32 with fn from_syntax(cursor) {
  let saved = cursor.mark()
  match cursor.take_token() {
    Some(t) =>
      match parse_signed_i32(t.text()) {
        Some(v) => Some(v)
        None => {
          cursor.restore(saved)
          None
        }
      }
    None => None
  }
}

///|
pub impl FromSyntax for Bool with fn from_syntax(cursor) {
  let saved = cursor.mark()
  match cursor.take_token() {
    Some(t) =>
      match t.text() {
        "true" => Some(true)
        "false" => Some(false)
        _ => {
          cursor.restore(saved)
          None
        }
      }
    None => None
  }
}

///|
/// Speculatively runs `parse` against `self`, restoring the cursor on `None`
/// and returning `None` for unmatched optional CST slots.
pub fn[T] SyntaxCursor::parse_optional(
  self : SyntaxCursor,
  parse : (SyntaxCursor) -> T?,
) -> T? {
  let saved = self.mark()
  match parse(self) {
    Some(v) => Some(v)
    None => {
      self.restore(saved)
      None
    }
  }
}

///|
/// Repeatedly runs `parse` against `self` until `None` or non-advancing
/// progress, restoring the cursor to its last committed position on exit.
pub fn[T] SyntaxCursor::parse_many(
  self : SyntaxCursor,
  parse : (SyntaxCursor) -> T?,
) -> Array[T] {
  let out : Array[T] = []
  for ;; {
    let saved = self.mark()
    match parse(self) {
      Some(v) => {
        if self.mark() <= saved {
          self.restore(saved)
          break
        }
        out.push(v)
      }
      None => {
        self.restore(saved)
        break
      }
    }
  }
  out
}

///|
pub impl[T : FromSyntax] FromSyntax for T? with fn from_syntax(cursor) {
  Some(cursor.parse_optional(fn(c) { T::from_syntax(c) }))
}

///|
pub impl[T : FromSyntax] FromSyntax for Array[T] with fn from_syntax(cursor) {
  Some(cursor.parse_many(fn(c) { T::from_syntax(c) }))
}
