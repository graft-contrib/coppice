///|
/// Errors raised by text edit application, reuse cursors, and batch syntax edits.
#derive(Debug, Eq)
pub suberror CoppiceError {
  OverlappingEdits(TextRange, TextRange)
  EditOutOfBounds(TextRange, TextSize)
  ForeignElement
  InvalidRootEdit
}

///|
pub impl Show for CoppiceError with fn output(
  self : CoppiceError,
  logger : &Logger,
) -> Unit {
  match self {
    OverlappingEdits(a, b) =>
      logger.write_string("overlapping text edits: \{a} and \{b}")
    EditOutOfBounds(range, len) =>
      logger.write_string("text edit \{range} exceeds document length \{len}")
    ForeignElement =>
      logger.write_string(
        "syntax element does not belong to the editor's target subtree",
      )
    InvalidRootEdit =>
      logger.write_string("invalid edit targeting the editor root node")
  }
}

///|
/// A UTF-16 code-unit offset or length inside a MoonBit `String`.
///
/// Always non-negative (`>= 0`). Aligns directly with `String::length()`,
/// `String::code_unit_at()`, and LSP UTF-16 positions.
#derive(Debug, Eq, Hash, Compare)
struct TextSize {
  raw : Int32
}

///|
/// Returns the zero offset/length.
pub fn TextSize::zero() -> TextSize {
  { raw: 0, }
}

///|
/// Creates a `TextSize` from a non-negative UTF-16 code-unit count.
/// Negative values are clamped to `0`.
pub fn TextSize::from_int(n : Int32) -> TextSize {
  { raw: if n < 0 { 0 } else { n }, }
}

///|
/// Creates a `TextSize` from `n`, returning `None` if `n < 0`.
pub fn TextSize::checked_from_int(n : Int32) -> TextSize? {
  if n < 0 {
    None
  } else {
    Some({ raw: n, })
  }
}

///|
/// Returns the UTF-16 length of `text`.
pub fn TextSize::of(text : String) -> TextSize {
  { raw: text.length(), }
}

///|
/// Returns the raw non-negative `Int32` UTF-16 code-unit value.
pub fn TextSize::to_int(self : TextSize) -> Int32 {
  self.raw
}

///|
/// Returns `true` when this size is `0`.
pub fn TextSize::is_zero(self : TextSize) -> Bool {
  self.raw == 0
}

///|
/// Adds two sizes, returning `None` on `Int32` overflow.
pub fn TextSize::checked_add(self : TextSize, other : TextSize) -> TextSize? {
  let sum = self.raw.to_int64() + other.raw.to_int64()
  if sum > 2147483647L {
    None
  } else {
    Some({ raw: sum.to_int(), })
  }
}

///|
/// Subtracts `other` from `self`, returning `None` if the result would be negative.
pub fn TextSize::checked_sub(self : TextSize, other : TextSize) -> TextSize? {
  if self.raw < other.raw {
    None
  } else {
    Some({ raw: self.raw - other.raw, })
  }
}

///|
/// Subtracts `other` from `self`, saturating at `0`.
pub fn TextSize::saturating_sub(self : TextSize, other : TextSize) -> TextSize {
  let d = self.raw - other.raw
  { raw: if d < 0 { 0 } else { d }, }
}

///|
pub impl Add for TextSize with fn add(self : TextSize, other : TextSize) -> TextSize {
  let sum = self.raw.to_int64() + other.raw.to_int64()
  { raw: if sum > 2147483647L { 2147483647 } else { sum.to_int() }, }
}

///|
pub impl Sub for TextSize with fn sub(self : TextSize, other : TextSize) -> TextSize {
  self.saturating_sub(other)
}

///|
pub impl Show for TextSize with fn output(self : TextSize, logger : &Logger) -> Unit {
  Show::output(self.raw, logger)
}

///|
/// A half-open UTF-16 text range `[start, end)` with invariant `start <= end`.
#derive(Debug, Eq, Hash, Compare)
struct TextRange {
  start : TextSize
  end : TextSize
}

///|
/// Creates a `TextRange` from `start` to `end` (clamping `end >= start`).
pub fn TextRange::new(start : TextSize, end : TextSize) -> TextRange {
  let clamped_end = if end < start { start } else { end }
  { start, end: clamped_end, }
}

///|
/// Creates a `TextRange` from `start` to `end`, returning `None` if `end < start`.
pub fn TextRange::checked_new(start : TextSize, end : TextSize) -> TextRange? {
  if end < start {
    None
  } else {
    Some({ start, end, })
  }
}

///|
/// Creates a `TextRange` starting at `offset` with length `len`.
pub fn TextRange::at(offset : TextSize, len : TextSize) -> TextRange {
  { start: offset, end: offset + len, }
}

///|
/// Creates a `TextRange` starting at `offset` with length `len`, returning `None` on overflow.
pub fn TextRange::checked_at(offset : TextSize, len : TextSize) -> TextRange? {
  match offset.checked_add(len) {
    Some(end) => Some({ start: offset, end, })
    None => None
  }
}

///|
/// Creates an empty `TextRange` anchored at `offset`.
pub fn TextRange::empty(offset : TextSize) -> TextRange {
  { start: offset, end: offset, }
}

///|
/// Creates a `TextRange` covering `[0, end)`.
pub fn TextRange::up_to(end : TextSize) -> TextRange {
  { start: TextSize::zero(), end, }
}

///|
/// Returns the inclusive start offset.
pub fn TextRange::start(self : TextRange) -> TextSize {
  self.start
}

///|
/// Returns the exclusive end offset.
pub fn TextRange::end(self : TextRange) -> TextSize {
  self.end
}

///|
/// Returns the length (`end - start`).
pub fn TextRange::length(self : TextRange) -> TextSize {
  self.end - self.start
}

///|
/// Returns `true` when `start == end`.
pub fn TextRange::is_empty(self : TextRange) -> Bool {
  self.start == self.end
}

///|
/// Shifts this range forward by `offset`.
pub fn TextRange::add_offset(self : TextRange, offset : TextSize) -> TextRange {
  { start: self.start + offset, end: self.end + offset, }
}

///|
/// Shifts this range forward by `offset`, returning `None` on `Int32` overflow.
pub fn TextRange::checked_add_offset(
  self : TextRange,
  offset : TextSize,
) -> TextRange? {
  match (self.start.checked_add(offset), self.end.checked_add(offset)) {
    (Some(s), Some(e)) => Some({ start: s, end: e, })
    _ => None
  }
}

///|
/// Shifts this range backward by `offset`, saturating at `0`.
pub fn TextRange::sub_offset(self : TextRange, offset : TextSize) -> TextRange {
  {
    start: self.start.saturating_sub(offset),
    end: self.end.saturating_sub(offset),
  }
}

///|
/// Shifts this range backward by `offset`, returning `None` if `start < offset`.
pub fn TextRange::checked_sub_offset(
  self : TextRange,
  offset : TextSize,
) -> TextRange? {
  match (self.start.checked_sub(offset), self.end.checked_sub(offset)) {
    (Some(s), Some(e)) => Some({ start: s, end: e, })
    _ => None
  }
}

///|
/// Returns `other` expressed relative to `self.start()`, or `None` if `self`
/// does not contain `other`.
pub fn TextRange::subtract(self : TextRange, other : TextRange) -> TextRange? {
  if self.contains_range(other) {
    other.checked_sub_offset(self.start)
  } else {
    None
  }
}

///|
/// Returns `true` when `start <= offset < end`.
pub fn TextRange::contains(self : TextRange, offset : TextSize) -> Bool {
  self.start <= offset && offset < self.end
}

///|
/// Returns `true` when `start <= offset <= end`.
pub fn TextRange::contains_inclusive(
  self : TextRange,
  offset : TextSize,
) -> Bool {
  self.start <= offset && offset <= self.end
}

///|
/// Returns `true` when `other` lies completely inside `self`.
pub fn TextRange::contains_range(self : TextRange, other : TextRange) -> Bool {
  self.start <= other.start && other.end <= self.end
}

///|
/// Returns `true` when `self` and `other` share a non-empty overlap
/// (or identical empty positions).
pub fn TextRange::overlaps(self : TextRange, other : TextRange) -> Bool {
  if self.is_empty() && other.is_empty() {
    self.start == other.start
  } else if self.is_empty() {
    other.start < self.start && self.start < other.end
  } else if other.is_empty() {
    self.start < other.start && other.start < self.end
  } else {
    self.start < other.end && other.start < self.end
  }
}

///|
/// Returns the intersection of `self` and `other`, or `None` if disjoint.
pub fn TextRange::intersect(self : TextRange, other : TextRange) -> TextRange? {
  let s = if self.start > other.start { self.start } else { other.start }
  let e = if self.end < other.end { self.end } else { other.end }
  if s <= e {
    Some({ start: s, end: e, })
  } else {
    None
  }
}

///|
/// Returns the smallest `TextRange` covering both `self` and `other`.
pub fn TextRange::cover(self : TextRange, other : TextRange) -> TextRange {
  let s = if self.start < other.start { self.start } else { other.start }
  let e = if self.end > other.end { self.end } else { other.end }
  { start: s, end: e, }
}

///|
/// Returns the smallest `TextRange` covering both `self` and `offset`.
pub fn TextRange::cover_offset(
  self : TextRange,
  offset : TextSize,
) -> TextRange {
  self.cover(TextRange::empty(offset))
}

///|
/// Clamps `offset` into the inclusive interval `[self.start(), self.end()]`.
pub fn TextRange::clamp_offset(self : TextRange, offset : TextSize) -> TextSize {
  if offset < self.start {
    self.start
  } else if offset > self.end {
    self.end
  } else {
    offset
  }
}

///|
/// Slices `text` using this range's UTF-16 offsets, returning `None` if the
/// range exceeds `text.length()`.
pub fn TextRange::checked_slice(self : TextRange, text : String) -> StringView? {
  let len = text.length()
  if self.start.raw < 0 || self.end.raw > len || self.end.raw < self.start.raw {
    None
  } else {
    Some(text[self.start.raw:self.end.raw])
  }
}

///|
/// Slices `text` using this range's UTF-16 offsets.
pub fn TextRange::slice(self : TextRange, text : String) -> StringView {
  let len = text.length()
  let s = if self.start.raw < 0 {
    0
  } else if self.start.raw > len {
    len
  } else {
    self.start.raw
  }
  let e = if self.end.raw < s {
    s
  } else if self.end.raw > len {
    len
  } else {
    self.end.raw
  }
  text[s:e]
}

///|
pub impl Show for TextRange with fn output(self : TextRange, logger : &Logger) -> Unit {
  logger.write_string("\{self.start}..\{self.end}")
}

///|
/// Zero-based line and column coordinate (matches LSP `Position`).
#derive(Debug, Eq, Hash, Compare)
pub(all) struct LineCol {
  line : Int32
  col : Int32
}

///|
/// Creates a 0-based `LineCol`.
pub fn LineCol::new(line : Int32, col : Int32) -> LineCol {
  { line, col, }
}

///|
/// Returns the 1-based line number for human-readable diagnostics.
pub fn LineCol::line_1based(self : LineCol) -> Int32 {
  self.line + 1
}

///|
/// Returns the 1-based column number for human-readable diagnostics.
pub fn LineCol::col_1based(self : LineCol) -> Int32 {
  self.col + 1
}

///|
pub impl Show for LineCol with fn output(self : LineCol, logger : &Logger) -> Unit {
  logger.write_string("\{self.line + 1}:\{self.col + 1}")
}

///|
fn is_high_surrogate(u : UInt16) -> Bool {
  u >= 0xD800 && u <= 0xDBFF
}

///|
fn is_low_surrogate(u : UInt16) -> Bool {
  u >= 0xDC00 && u <= 0xDFFF
}

///|
/// Precomputed line-start index enabling `O(log L)` conversion between
/// UTF-16 `TextSize` offsets and `LineCol` coordinates (plus UTF-8/UTF-32
/// conversions with a per-line ASCII fast path).
struct LineIndex {
  line_starts : FixedArray[Int32]
  line_ends : FixedArray[Int32]
  wide_lines : Map[Int32, Bool]
  text_len : Int32
  ascii_only : Bool
}

///|
/// Builds a `LineIndex` for `text`, recognizing `\n`, `\r\n`, and `\r` line breaks.
pub fn LineIndex::new(text : String) -> LineIndex {
  let starts : Array[Int32] = [0]
  let ends : Array[Int32] = []
  let wide_lines : Map[Int32, Bool] = Map([])
  let len = text.length()
  let mut line_idx = 0
  let mut line_wide = false
  let lf : UInt16 = 0x000A
  let cr : UInt16 = 0x000D
  let mut i = 0
  while i < len {
    let u = text.code_unit_at(i)
    if u >= 0x0080 {
      line_wide = true
    }
    if u == lf {
      if line_wide {
        wide_lines[line_idx] = true
        line_wide = false
      }
      ends.push(i)
      starts.push(i + 1)
      line_idx += 1
      i += 1
    } else if u == cr {
      if line_wide {
        wide_lines[line_idx] = true
        line_wide = false
      }
      ends.push(i)
      if i + 1 < len && text.code_unit_at(i + 1) == lf {
        starts.push(i + 2)
        i += 2
      } else {
        starts.push(i + 1)
        i += 1
      }
      line_idx += 1
    } else {
      i += 1
    }
  }
  if line_wide {
    wide_lines[line_idx] = true
  }
  ends.push(len)
  {
    line_starts: FixedArray::makei(starts.length(), idx => starts[idx]),
    line_ends: FixedArray::makei(ends.length(), idx => ends[idx]),
    ascii_only: wide_lines.is_empty(),
    wide_lines,
    text_len: len,
  }
}

///|
/// Returns `true` when every code unit in the indexed text is ASCII (`< 0x80`).
pub fn LineIndex::is_ascii_only(self : LineIndex) -> Bool {
  self.ascii_only
}

///|
/// Returns `true` when `line` is in bounds and contains only ASCII code units (`< 0x80`).
pub fn LineIndex::is_line_ascii(self : LineIndex, line : Int32) -> Bool {
  if line < 0 || line >= self.line_starts.length() {
    return false
  }
  !self.wide_lines.contains(line)
}

///|
/// Returns the number of lines in the indexed document (always `>= 1`).
pub fn LineIndex::line_count(self : LineIndex) -> Int32 {
  self.line_starts.length()
}

///|
/// Returns the total UTF-16 length of the indexed document.
pub fn LineIndex::text_len(self : LineIndex) -> Int32 {
  self.text_len
}

///|
/// Returns the full UTF-16 range of `line` (including trailing line break),
/// or `None` if `line` is out of bounds.
pub fn LineIndex::line_range(self : LineIndex, line : Int32) -> TextRange? {
  if line < 0 || line >= self.line_starts.length() {
    return None
  }
  let s = self.line_starts[line]
  let e = if line + 1 < self.line_starts.length() {
    self.line_starts[line + 1]
  } else {
    self.text_len
  }
  Some(TextRange::new(TextSize::from_int(s), TextSize::from_int(e)))
}

///|
/// Returns the UTF-16 range of `line` excluding any trailing `\r`/`\n` terminator,
/// or `None` if `line` is out of bounds.
pub fn LineIndex::line_range_trimmed(
  self : LineIndex,
  line : Int32,
) -> TextRange? {
  if line < 0 || line >= self.line_starts.length() {
    return None
  }
  let s = self.line_starts[line]
  let e = self.line_ends[line]
  Some(TextRange::new(TextSize::from_int(s), TextSize::from_int(e)))
}

///|
/// Returns the full slice of `text` for `line` (including trailing line break),
/// or `None` if `line` is out of bounds or exceeds `text.length()`.
pub fn LineIndex::line_text(
  self : LineIndex,
  line : Int32,
  text : String,
) -> StringView? {
  match self.line_range(line) {
    Some(r) => r.checked_slice(text)
    None => None
  }
}

///|
/// Returns the slice of `text` for `line` excluding any trailing `\r`/`\n`
/// terminator, or `None` if `line` is out of bounds or exceeds `text.length()`.
pub fn LineIndex::line_text_trimmed(
  self : LineIndex,
  line : Int32,
  text : String,
) -> StringView? {
  match self.line_range_trimmed(line) {
    Some(r) => r.checked_slice(text)
    None => None
  }
}

///|
/// Returns the UTF-16 length of `line` excluding any trailing `\r`/`\n`
/// terminator, or `None` if `line` is out of bounds.
pub fn LineIndex::line_len(self : LineIndex, line : Int32) -> TextSize? {
  if line < 0 || line >= self.line_starts.length() {
    return None
  }
  Some(TextSize::from_int(self.line_ends[line] - self.line_starts[line]))
}

///|
/// Converts a UTF-16 `TextRange` to a pair of 0-based UTF-16 `LineCol` endpoints.
pub fn LineIndex::range(
  self : LineIndex,
  range : TextRange,
) -> (LineCol, LineCol) {
  (self.line_col(range.start()), self.line_col(range.end()))
}

///|
/// Converts a pair of 0-based UTF-16 `LineCol` endpoints back to a `TextRange`,
/// returning `None` if either endpoint is invalid or `end < start`.
pub fn LineIndex::text_range(
  self : LineIndex,
  start : LineCol,
  end : LineCol,
) -> TextRange? {
  match (self.offset(start), self.offset(end)) {
    (Some(s), Some(e)) => TextRange::checked_new(s, e)
    _ => None
  }
}

///|
/// Converts a pair of 0-based UTF-16 `LineCol` endpoints to a `TextRange`,
/// clamping out-of-range positions to valid document boundaries.
pub fn LineIndex::text_range_clamped(
  self : LineIndex,
  start : LineCol,
  end : LineCol,
) -> TextRange {
  TextRange::new(self.offset_clamped(start), self.offset_clamped(end))
}

///|
/// Converts a UTF-16 `TextSize` offset to a 0-based UTF-16 `LineCol` in `O(log L)`.
///
/// Offsets beyond `text_len` are clamped to `text_len`. Offsets falling between
/// `\r` and `\n` of a CRLF terminator are clamped to the line's trimmed end so
/// that `self.offset(self.line_col(off))` always succeeds.
pub fn LineIndex::line_col(self : LineIndex, offset : TextSize) -> LineCol {
  let target = if offset.raw > self.text_len {
    self.text_len
  } else {
    offset.raw
  }
  let mut lo = 0
  let mut hi = self.line_starts.length()
  while lo + 1 < hi {
    let mid = lo + (hi - lo) / 2
    if self.line_starts[mid] <= target {
      lo = mid
    } else {
      hi = mid
    }
  }
  let clamped = if target > self.line_ends[lo] {
    self.line_ends[lo]
  } else {
    target
  }
  { line: lo, col: clamped - self.line_starts[lo], }
}

///|
/// Converts a 0-based UTF-16 `LineCol` back to a UTF-16 `TextSize` offset.
///
/// Returns `None` if `line` or `col` is negative, exceeds the line's trimmed
/// end (preventing positions between `\r` and `\n` on CRLF lines), or is out
/// of bounds.
pub fn LineIndex::offset(self : LineIndex, pos : LineCol) -> TextSize? {
  if pos.line < 0 || pos.col < 0 || pos.line >= self.line_starts.length() {
    return None
  }
  let start = self.line_starts[pos.line]
  let end = self.line_ends[pos.line]
  let off = start.to_int64() + pos.col.to_int64()
  if off <= end.to_int64() && off <= self.text_len.to_int64() {
    Some(TextSize::from_int(off.to_int()))
  } else {
    None
  }
}

///|
/// Converts a 0-based UTF-16 `LineCol` to a UTF-16 `TextSize`, clamping
/// out-of-range lines and columns to valid document boundaries.
pub fn LineIndex::offset_clamped(self : LineIndex, pos : LineCol) -> TextSize {
  if pos.line < 0 {
    return TextSize::zero()
  }
  if pos.line >= self.line_starts.length() {
    return TextSize::from_int(self.text_len)
  }
  let start = self.line_starts[pos.line]
  let end = self.line_ends[pos.line]
  if pos.col <= 0 {
    return TextSize::from_int(start)
  }
  let off = start.to_int64() + pos.col.to_int64()
  if off > end.to_int64() {
    TextSize::from_int(end)
  } else {
    TextSize::from_int(off.to_int())
  }
}

///|
/// Converts a UTF-16 `TextSize` offset to a 0-based UTF-8 byte-column `LineCol`.
///
/// Uses an `O(log L)` fast path when `self.is_ascii_only()` or the target line
/// is ASCII. Offsets between `\r` and `\n` of a CRLF line break are clamped to
/// the line's trimmed end, matching `line_col`.
pub fn LineIndex::line_col_utf8(
  self : LineIndex,
  offset : TextSize,
  text : String,
) -> LineCol {
  let lc16 = self.line_col(offset)
  if self.ascii_only || !self.wide_lines.contains(lc16.line) {
    return lc16
  }
  let start = self.line_starts[lc16.line]
  let target = start + lc16.col
  let limit = if target > text.length() { text.length() } else { target }
  let mut bytes = 0
  let mut i = start
  while i < limit {
    let u = text.code_unit_at(i)
    if u < 0x0080 {
      bytes += 1
      i += 1
    } else if u < 0x0800 {
      bytes += 2
      i += 1
    } else if is_high_surrogate(u) &&
      i + 1 < text.length() &&
      is_low_surrogate(text.code_unit_at(i + 1)) {
      if i + 2 <= limit {
        bytes += 4
        i += 2
      } else {
        break
      }
    } else {
      bytes += 3
      i += 1
    }
  }
  { line: lc16.line, col: bytes, }
}

///|
/// Converts a UTF-16 `TextSize` offset to a 0-based UTF-32 (Unicode scalar) `LineCol`.
///
/// Uses an `O(log L)` fast path when `self.is_ascii_only()` or the target line
/// is ASCII. Offsets between `\r` and `\n` of a CRLF line break are clamped to
/// the line's trimmed end, matching `line_col`.
pub fn LineIndex::line_col_utf32(
  self : LineIndex,
  offset : TextSize,
  text : String,
) -> LineCol {
  let lc16 = self.line_col(offset)
  if self.ascii_only || !self.wide_lines.contains(lc16.line) {
    return lc16
  }
  let start = self.line_starts[lc16.line]
  let target = start + lc16.col
  let limit = if target > text.length() { text.length() } else { target }
  let mut scalars = 0
  let mut i = start
  while i < limit {
    let u = text.code_unit_at(i)
    if is_high_surrogate(u) &&
      i + 1 < text.length() &&
      is_low_surrogate(text.code_unit_at(i + 1)) {
      if i + 2 <= limit {
        scalars += 1
        i += 2
      } else {
        break
      }
    } else {
      scalars += 1
      i += 1
    }
  }
  { line: lc16.line, col: scalars, }
}

///|
/// Converts a 0-based UTF-8 byte-column `LineCol` back to a UTF-16 `TextSize` offset.
pub fn LineIndex::offset_from_utf8(
  self : LineIndex,
  pos : LineCol,
  text : String,
) -> TextSize? {
  if self.ascii_only || !self.wide_lines.contains(pos.line) {
    return self.offset(pos)
  }
  if pos.line < 0 || pos.col < 0 || pos.line >= self.line_starts.length() {
    return None
  }
  let start = self.line_starts[pos.line]
  let line_end = self.line_ends[pos.line]
  let text_len = text.length()
  let limit = if line_end < text_len { line_end } else { text_len }
  let mut i = start
  let mut bytes = 0
  while bytes < pos.col {
    if i >= limit {
      return None
    }
    let u = text.code_unit_at(i)
    if u < 0x0080 {
      bytes += 1
      i += 1
    } else if u < 0x0800 {
      bytes += 2
      i += 1
    } else if is_high_surrogate(u) &&
      i + 1 < limit &&
      is_low_surrogate(text.code_unit_at(i + 1)) {
      bytes += 4
      i += 2
    } else {
      bytes += 3
      i += 1
    }
  }
  if bytes == pos.col && i <= limit && i <= self.text_len {
    Some(TextSize::from_int(i))
  } else {
    None
  }
}

///|
/// Converts a 0-based UTF-32 (Unicode scalar) `LineCol` back to a UTF-16 `TextSize` offset.
pub fn LineIndex::offset_from_utf32(
  self : LineIndex,
  pos : LineCol,
  text : String,
) -> TextSize? {
  if self.ascii_only || !self.wide_lines.contains(pos.line) {
    return self.offset(pos)
  }
  if pos.line < 0 || pos.col < 0 || pos.line >= self.line_starts.length() {
    return None
  }
  let start = self.line_starts[pos.line]
  let line_end = self.line_ends[pos.line]
  let text_len = text.length()
  let limit = if line_end < text_len { line_end } else { text_len }
  let mut i = start
  let mut scalars = 0
  while scalars < pos.col {
    if i >= limit {
      return None
    }
    let u = text.code_unit_at(i)
    if is_high_surrogate(u) &&
      i + 1 < limit &&
      is_low_surrogate(text.code_unit_at(i + 1)) {
      scalars += 1
      i += 2
    } else {
      scalars += 1
      i += 1
    }
  }
  if i <= limit && i <= self.text_len {
    Some(TextSize::from_int(i))
  } else {
    None
  }
}

///|
/// A replacement edit over a UTF-16 `TextRange`.
#derive(Debug, Eq, Hash)
pub(all) struct TextEdit {
  range : TextRange
  replacement : String
}

///|
/// Creates a `TextEdit` replacing `range` with `replacement`.
pub fn TextEdit::new(range : TextRange, replacement : String) -> TextEdit {
  { range, replacement, }
}

///|
/// Creates a pure insertion `TextEdit` inserting `text` at `offset`.
pub fn TextEdit::insert(offset : TextSize, text : String) -> TextEdit {
  { range: TextRange::empty(offset), replacement: text, }
}

///|
/// Creates a pure deletion `TextEdit` removing `range`.
pub fn TextEdit::delete(range : TextRange) -> TextEdit {
  { range, replacement: "", }
}

///|
/// Returns `true` when this edit deletes nothing and inserts nothing.
pub fn TextEdit::is_noop(self : TextEdit) -> Bool {
  self.range.is_empty() && self.replacement.is_empty()
}

///|
/// Returns the signed UTF-16 length change (`replacement.length() - range.length()`).
pub fn TextEdit::len_delta(self : TextEdit) -> Int32 {
  self.replacement.length() - self.range.length().to_int()
}

///|
priv struct EditSpan {
  src_start : Int64
  src_end : Int64
  dst_start : Int64
  dst_end : Int64
}

///|
fn clamp_int64_to_text_size(v : Int64) -> TextSize {
  if v <= 0L {
    TextSize::zero()
  } else if v >= 2147483647L {
    TextSize::from_int(2147483647)
  } else {
    TextSize::from_int(v.to_int())
  }
}

///|
fn validate_and_sort_edits(
  edits : ArrayView[TextEdit],
  doc_len? : TextSize,
) -> Array[TextEdit] raise CoppiceError {
  let sorted : Array[TextEdit] = Array(capacity=edits.length())
  for edit in edits {
    if doc_len is Some(max_len) && edit.range.end() > max_len {
      raise EditOutOfBounds(edit.range, max_len)
    }
    sorted.push(edit)
  }
  sorted.sort_by((a, b) => {
    let sc = Compare::compare(a.range.start(), b.range.start())
    if sc != 0 {
      sc
    } else {
      Compare::compare(a.range.end(), b.range.end())
    }
  })
  for i in 1..<sorted.length() {
    let prev = sorted[i - 1]
    let curr = sorted[i]
    if prev.range.end() > curr.range.start() {
      raise OverlappingEdits(prev.range, curr.range)
    }
  }
  sorted
}

///|
fn build_edit_spans(sorted : Array[TextEdit], invert : Bool) -> Array[EditSpan] {
  let spans : Array[EditSpan] = Array(capacity=sorted.length())
  let mut delta : Int64 = 0L
  for edit in sorted {
    let os = edit.range.start().to_int().to_int64()
    let oe = edit.range.end().to_int().to_int64()
    let ns = os + delta
    let ne = ns + edit.replacement.length().to_int64()
    delta += edit.replacement.length().to_int64() - (oe - os)
    if invert {
      spans.push({ src_start: ns, src_end: ne, dst_start: os, dst_end: oe, })
    } else {
      spans.push({ src_start: os, src_end: oe, dst_start: ns, dst_end: ne, })
    }
  }
  spans
}

///|
fn map_point_through_spans(
  spans : Array[EditSpan],
  offset : Int64,
  shift_at_insertion : Bool,
  interior_to_end : Bool,
) -> TextSize {
  let mut delta : Int64 = 0L
  for span in spans {
    if offset < span.src_start {
      return clamp_int64_to_text_size(offset + delta)
    }
    if span.src_start == span.src_end {
      if offset == span.src_start && !shift_at_insertion {
        return clamp_int64_to_text_size(offset + delta)
      }
      delta = span.dst_end - span.src_end
    } else if offset == span.src_start {
      return clamp_int64_to_text_size(span.dst_start)
    } else if offset < span.src_end {
      return clamp_int64_to_text_size(
        if interior_to_end {
          span.dst_end
        } else {
          span.dst_start
        },
      )
    } else {
      delta = span.dst_end - span.src_end
    }
  }
  clamp_int64_to_text_size(offset + delta)
}

///|
fn map_range_with_spans(
  spans : Array[EditSpan],
  range : TextRange,
) -> TextRange {
  if range.is_empty() {
    let p = map_point_through_spans(
      spans,
      range.start().to_int().to_int64(),
      true,
      true,
    )
    TextRange::empty(p)
  } else {
    let s = map_point_through_spans(
      spans,
      range.start().to_int().to_int64(),
      true,
      false,
    )
    let e = map_point_through_spans(
      spans,
      range.end().to_int().to_int64(),
      false,
      true,
    )
    TextRange::new(s, e)
  }
}

///|
/// Maps an old-document UTF-16 offset forward across a batch of non-overlapping
/// `edits` into new-document coordinates.
pub fn map_offset_forward(
  offset : TextSize,
  edits : ArrayView[TextEdit],
) -> TextSize raise CoppiceError {
  if edits.is_empty() {
    return offset
  }
  let sorted = validate_and_sort_edits(edits)
  let spans = build_edit_spans(sorted, false)
  map_point_through_spans(spans, offset.to_int().to_int64(), true, true)
}

///|
/// Maps a new-document UTF-16 offset backward across a batch of non-overlapping
/// `edits` into old-document coordinates.
pub fn map_offset_backward(
  offset : TextSize,
  edits : ArrayView[TextEdit],
) -> TextSize raise CoppiceError {
  if edits.is_empty() {
    return offset
  }
  let sorted = validate_and_sort_edits(edits)
  let spans = build_edit_spans(sorted, true)
  map_point_through_spans(spans, offset.to_int().to_int64(), true, true)
}

///|
/// Maps an old-document UTF-16 `TextRange` forward across a batch of
/// non-overlapping `edits` into new-document coordinates.
pub fn map_range_forward(
  range : TextRange,
  edits : ArrayView[TextEdit],
) -> TextRange raise CoppiceError {
  if edits.is_empty() {
    return range
  }
  let sorted = validate_and_sort_edits(edits)
  let spans = build_edit_spans(sorted, false)
  map_range_with_spans(spans, range)
}

///|
/// Maps a new-document UTF-16 `TextRange` backward across a batch of
/// non-overlapping `edits` into old-document coordinates.
pub fn map_range_backward(
  range : TextRange,
  edits : ArrayView[TextEdit],
) -> TextRange raise CoppiceError {
  if edits.is_empty() {
    return range
  }
  let sorted = validate_and_sort_edits(edits)
  let spans = build_edit_spans(sorted, true)
  map_range_with_spans(spans, range)
}

///|
/// Applies a sequence of UTF-16 `TextEdit`s one by one, where each edit is
/// expressed in the coordinates of the text resulting from all preceding edits
/// (matching LSP `didChange` incremental content changes).
pub fn apply_sequential_edits(
  text : String,
  edits : ArrayView[TextEdit],
) -> String raise CoppiceError {
  let mut curr = text
  for edit in edits {
    let doc_len = TextSize::of(curr)
    if edit.range.end() > doc_len {
      raise EditOutOfBounds(edit.range, doc_len)
    }
    if edit.is_noop() {
      continue
    }
    let s = edit.range.start().to_int()
    let e = edit.range.end().to_int()
    let out = StringBuilder()
    if s > 0 {
      out.write_view(curr[0:s])
    }
    out.write_string(edit.replacement)
    if e < curr.length() {
      out.write_view(curr[e:curr.length()])
    }
    curr = out.to_string()
  }
  curr
}

///|
/// Applies a batch of non-overlapping UTF-16 `TextEdit`s to `text`.
///
/// Edits may be passed in any order. Raises `CoppiceError::EditOutOfBounds` if
/// any edit exceeds `text.length()`, or `CoppiceError::OverlappingEdits` if any
/// two edits overlap.
pub fn apply_edits(
  text : String,
  edits : ArrayView[TextEdit],
) -> String raise CoppiceError {
  if edits.is_empty() {
    return text
  }
  let sorted = validate_and_sort_edits(edits, doc_len=TextSize::of(text))
  let out = StringBuilder()
  let mut cursor = 0
  for edit in sorted {
    let s = edit.range.start().to_int()
    let e = edit.range.end().to_int()
    if s > cursor {
      out.write_view(text[cursor:s])
    }
    out.write_string(edit.replacement)
    cursor = e
  }
  if cursor < text.length() {
    out.write_view(text[cursor:text.length()])
  }
  out.to_string()
}
