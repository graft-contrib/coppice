///|
/// Language-agnostic compact syntax kind tag shared between Green and Red trees.
#derive(Debug, Eq, Hash, Compare)
struct SyntaxKind {
  raw : Int32
}

///|
/// Wraps a raw integer identifier as a `SyntaxKind`.
pub fn SyntaxKind::new(raw : Int32) -> SyntaxKind {
  { raw, }
}

///|
/// Returns the raw integer identifier.
pub fn SyntaxKind::raw(self : SyntaxKind) -> Int32 {
  self.raw
}

///|
pub impl Show for SyntaxKind with fn output(self : SyntaxKind, logger : &Logger) -> Unit {
  logger.write_string("SyntaxKind(")
  Show::output(self.raw, logger)
  logger.write_char(')')
}

///|
/// Mapping trait connecting a language's strongly-typed syntax kind enum
/// to compact `SyntaxKind` values.
pub(open) trait Language {
  fn kind_from_raw(SyntaxKind) -> Self
  fn kind_to_raw(Self) -> SyntaxKind
}

///|
/// Traversal direction for sibling iterators.
#derive(Debug, Eq, Hash)
pub(all) enum Direction {
  Next
  Prev
}
