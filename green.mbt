///|
/// SplitMix64 finalizer for spreading 64-bit structural hashes uniformly.
fn mix64(x : UInt64) -> UInt64 {
  let mut z = x
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
fn hash_u64_combine(acc : UInt64, v : UInt64) -> UInt64 {
  mix64(acc ^ (v + 0x9E37_79B9_7F4A_7C15UL + (acc << 6) + (acc >> 2)))
}

///|
fn hash_token64(kind : SyntaxKind, text : String) -> UInt64 {
  let mut h : UInt64 = 0xCBF2_9CE4_8422_2325UL
  h = (h ^ 0x544F_4B4EUL) * 0x0000_0100_0000_01B3UL
  h = (h ^ kind.raw().reinterpret_as_uint().to_uint64()) *
    0x0000_0100_0000_01B3UL
  let len = text.length()
  for i in 0..<len {
    h = (h ^ text.code_unit_at(i).to_uint64()) * 0x0000_0100_0000_01B3UL
  }
  h = (h ^ len.to_uint64()) * 0x0000_0100_0000_01B3UL
  mix64(h)
}

///|
fn hash_node_init(kind : SyntaxKind) -> UInt64 {
  hash_u64_combine(
    0x4E4F_4445_9E37_79B9UL,
    kind.raw().reinterpret_as_uint().to_uint64(),
  )
}

///|
fn hash_node_finish(h : UInt64, count : Int32) -> UInt64 {
  mix64(hash_u64_combine(h, count.to_uint64()))
}

///|
priv struct NodeFingerprint {
  hash : UInt64
  text_len : TextSize
}

///|
fn hash_node_elements64(
  kind : SyntaxKind,
  elements : ArrayView[GreenElement],
) -> NodeFingerprint {
  let mut h = hash_node_init(kind)
  let mut total = TextSize::zero()
  for i in 0..<elements.length() {
    let el = elements[i]
    h = hash_u64_combine(h, el.hash64())
    total = total + el.text_len()
  }
  { hash: hash_node_finish(h, elements.length()), text_len: total, }
}

///|
/// Immutable leaf token stored in the Green Tree.
///
/// Position-independent and safe to share across trees and subtrees.
struct GreenToken {
  kind : SyntaxKind
  text : String
  hash : UInt64
}

///|
/// Creates a new `GreenToken` with a precomputed 64-bit structural hash.
pub fn GreenToken::new(kind : SyntaxKind, text : String) -> GreenToken {
  { kind, text, hash: hash_token64(kind, text), }
}

///|
/// Returns the token's `SyntaxKind`.
pub fn GreenToken::kind(self : GreenToken) -> SyntaxKind {
  self.kind
}

///|
/// Returns the exact source text of this token.
pub fn GreenToken::text(self : GreenToken) -> String {
  self.text
}

///|
/// Returns the UTF-16 length of this token's text.
pub fn GreenToken::text_len(self : GreenToken) -> TextSize {
  TextSize::from_int(self.text.length())
}

///|
/// Returns the precomputed 64-bit structural hash.
pub fn GreenToken::hash64(self : GreenToken) -> UInt64 {
  self.hash
}

///|
pub impl Eq for GreenToken with fn equal(self : GreenToken, other : GreenToken) -> Bool {
  if physical_equal(self, other) {
    return true
  }
  self.hash == other.hash && self.kind == other.kind && self.text == other.text
}

///|
pub impl Hash for GreenToken with fn hash_combine(
  self : GreenToken,
  hasher : Hasher,
) -> Unit {
  hasher.combine_uint64(self.hash)
}

///|
pub impl Show for GreenToken with fn output(self : GreenToken, logger : &Logger) -> Unit {
  logger.write_string(self.text)
}

///|
pub impl Debug for GreenToken with fn to_repr(self : GreenToken) -> Repr {
  Repr::ctor("GreenToken", [
    (Some("kind"), Debug::to_repr(self.kind)),
    (Some("text"), Debug::to_repr(self.text)),
  ])
}

///|
/// Position-independent Green element used as input to builders and editing APIs.
#derive(Debug, Eq, Hash)
pub(all) enum GreenElement {
  Node(GreenNode)
  Token(GreenToken)
}

///|
/// Returns the element's `SyntaxKind`.
pub fn GreenElement::kind(self : GreenElement) -> SyntaxKind {
  match self {
    Node(n) => n.kind()
    Token(t) => t.kind()
  }
}

///|
/// Returns the element's UTF-16 length.
pub fn GreenElement::text_len(self : GreenElement) -> TextSize {
  match self {
    Node(n) => n.text_len()
    Token(t) => t.text_len()
  }
}

///|
/// Returns the element's precomputed 64-bit structural hash.
pub fn GreenElement::hash64(self : GreenElement) -> UInt64 {
  match self {
    Node(n) => n.hash64()
    Token(t) => t.hash64()
  }
}

///|
/// Returns the inner `GreenNode` if this is a node element.
pub fn GreenElement::as_node(self : GreenElement) -> GreenNode? {
  match self {
    Node(n) => Some(n)
    Token(_) => None
  }
}

///|
/// Returns the inner `GreenToken` if this is a token element.
pub fn GreenElement::as_token(self : GreenElement) -> GreenToken? {
  match self {
    Token(t) => Some(t)
    Node(_) => None
  }
}

///|
/// A child stored inside a `GreenNode`, paired with its relative UTF-16 offset.
#derive(Debug, Eq, Hash)
pub enum GreenChild {
  Node(rel_offset~ : TextSize, node~ : GreenNode)
  Token(rel_offset~ : TextSize, token~ : GreenToken)
}

///|
/// Returns the child's `SyntaxKind`.
pub fn GreenChild::kind(self : GreenChild) -> SyntaxKind {
  match self {
    Node(node=n, ..) => n.kind()
    Token(token=t, ..) => t.kind()
  }
}

///|
/// Returns the child's relative UTF-16 offset within its parent `GreenNode`.
pub fn GreenChild::rel_offset(self : GreenChild) -> TextSize {
  match self {
    Node(rel_offset~, ..) | Token(rel_offset~, ..) => rel_offset
  }
}

///|
/// Returns the child's UTF-16 text length.
pub fn GreenChild::text_len(self : GreenChild) -> TextSize {
  match self {
    Node(node=n, ..) => n.text_len()
    Token(token=t, ..) => t.text_len()
  }
}

///|
/// Returns the child's precomputed 64-bit structural hash.
pub fn GreenChild::hash64(self : GreenChild) -> UInt64 {
  match self {
    Node(node=n, ..) => n.hash64()
    Token(token=t, ..) => t.hash64()
  }
}

///|
/// Returns the inner `GreenNode` if this child is a node.
pub fn GreenChild::as_node(self : GreenChild) -> GreenNode? {
  match self {
    Node(node=n, ..) => Some(n)
    Token(..) => None
  }
}

///|
/// Returns the inner `GreenToken` if this child is a token.
pub fn GreenChild::as_token(self : GreenChild) -> GreenToken? {
  match self {
    Token(token=t, ..) => Some(t)
    Node(..) => None
  }
}

///|
/// Converts this child to a position-independent `GreenElement`.
pub fn GreenChild::to_element(self : GreenChild) -> GreenElement {
  match self {
    Node(node=n, ..) => GreenElement::Node(n)
    Token(token=t, ..) => GreenElement::Token(t)
  }
}

///|
fn GreenChild::write_text(self : GreenChild, logger : &Logger) -> Unit {
  match self {
    Node(node=n, ..) => n.write_text(logger)
    Token(token=t, ..) => logger.write_string(t.text)
  }
}

///|
/// Immutable, position-independent interior node in the Green Tree.
///
/// Children are stored in a flat `FixedArray` with precomputed relative UTF-16
/// offsets for cache locality and `O(log k)` offset lookups.
struct GreenNode {
  kind : SyntaxKind
  text_len : TextSize
  hash : UInt64
  children : FixedArray[GreenChild]
}

///|
fn green_child_matches_element(ch : GreenChild, el : GreenElement) -> Bool {
  match (ch, el) {
    (GreenChild::Node(node=a, ..), GreenElement::Node(b)) => a == b
    (GreenChild::Token(token=a, ..), GreenElement::Token(b)) => a == b
    _ => false
  }
}

///|
fn build_green_children_from_view(
  elements : ArrayView[GreenElement],
) -> FixedArray[GreenChild] {
  let count = elements.length()
  let mut offset = TextSize::zero()
  FixedArray::makei(count, i => {
    let el = elements[i]
    let child : GreenChild = match el {
      Node(node) => GreenChild::Node(rel_offset=offset, node~)
      Token(token) => GreenChild::Token(rel_offset=offset, token~)
    }
    offset = offset + el.text_len()
    child
  })
}

///|
fn build_green_node_uninterned(
  kind : SyntaxKind,
  count : Int32,
  element_at : (Int32) -> GreenElement,
) -> GreenNode {
  let mut offset = TextSize::zero()
  let mut h = hash_node_init(kind)
  let children = FixedArray::makei(count, i => {
    let el = element_at(i)
    h = hash_u64_combine(h, el.hash64())
    let child : GreenChild = match el {
      Node(node) => GreenChild::Node(rel_offset=offset, node~)
      Token(token) => GreenChild::Token(rel_offset=offset, token~)
    }
    offset = offset + el.text_len()
    child
  })
  { kind, text_len: offset, hash: hash_node_finish(h, count), children, }
}

///|
/// Creates a `GreenNode` from position-independent `GreenElement` children,
/// computing relative offsets, total text length, and 64-bit structural hash
/// in one pass.
pub fn GreenNode::new(
  kind : SyntaxKind,
  elements : ArrayView[GreenElement],
) -> GreenNode {
  build_green_node_uninterned(kind, elements.length(), i => elements[i])
}

///|
/// Returns this node's `SyntaxKind`.
pub fn GreenNode::kind(self : GreenNode) -> SyntaxKind {
  self.kind
}

///|
/// Returns the total UTF-16 length of all descendant tokens.
pub fn GreenNode::text_len(self : GreenNode) -> TextSize {
  self.text_len
}

///|
/// Returns the number of direct children (nodes + tokens).
pub fn GreenNode::children_count(self : GreenNode) -> Int32 {
  self.children.length()
}

///|
/// Binary searches this node's direct children for the child covering relative
/// offset `rel`, returning `(index, child)` or `None` if empty or out of bounds.
pub fn GreenNode::child_at_offset(
  self : GreenNode,
  rel : TextSize,
) -> (Int32, GreenChild)? {
  let count = self.children.length()
  if count == 0 || rel >= self.text_len {
    return None
  }
  let mut lo = 0
  let mut hi = count
  while lo + 1 < hi {
    let mid = lo + (hi - lo) / 2
    if self.children[mid].rel_offset() <= rel {
      lo = mid
    } else {
      hi = mid
    }
  }
  let ch = self.children[lo]
  if ch.rel_offset() <= rel && rel < ch.rel_offset() + ch.text_len() {
    Some((lo, ch))
  } else {
    None
  }
}

///|
/// Returns the direct child at `index`, or `None` if out of bounds.
pub fn GreenNode::child_at(self : GreenNode, index : Int32) -> GreenChild? {
  if index >= 0 && index < self.children.length() {
    Some(self.children[index])
  } else {
    None
  }
}

///|
/// Returns a lazy iterator over direct children without allocating an `Array`.
pub fn GreenNode::children(self : GreenNode) -> Iter[GreenChild] {
  let mut i = 0
  let len = self.children.length()
  Iter(() => {
    if i < len {
      let c = self.children[i]
      i += 1
      Some(c)
    } else {
      None
    }
  })
}

///|
/// Returns the precomputed 64-bit structural hash.
pub fn GreenNode::hash64(self : GreenNode) -> UInt64 {
  self.hash
}

///|
fn GreenNode::write_text(self : GreenNode, logger : &Logger) -> Unit {
  for i in 0..<self.children.length() {
    self.children[i].write_text(logger)
  }
}

///|
/// Returns the exact lossless source text covered by this subtree.
pub fn GreenNode::text(self : GreenNode) -> String {
  let buf = StringBuilder()
  self.write_text(buf)
  buf.to_string()
}

///|
fn intern_node_with_kind(
  cache : NodeCache,
  node : GreenNode,
  kind : SyntaxKind,
) -> GreenNode {
  let len = node.children.length()
  let buf : Array[GreenElement] = Array(capacity=len)
  for i in 0..<len {
    buf.push(node.children[i].to_element())
  }
  cache.node(kind, buf)
}

///|
fn intern_node_replace(
  cache : NodeCache,
  node : GreenNode,
  index : Int32,
  replacement : GreenElement,
) -> GreenNode {
  let len = node.children.length()
  let buf : Array[GreenElement] = Array(capacity=len)
  for i in 0..<len {
    buf.push(
      if i == index {
        replacement
      } else {
        node.children[i].to_element()
      },
    )
  }
  cache.node(node.kind, buf)
}

///|
fn intern_node_splice(
  cache : NodeCache,
  node : GreenNode,
  s : Int32,
  e : Int32,
  replacements : ArrayView[GreenElement],
) -> GreenNode {
  let len = node.children.length()
  let repl_len = replacements.length()
  let buf : Array[GreenElement] = Array(capacity=len - (e - s) + repl_len)
  for i in 0..<s {
    buf.push(node.children[i].to_element())
  }
  for i in 0..<repl_len {
    buf.push(replacements[i])
  }
  for i in e..<len {
    buf.push(node.children[i].to_element())
  }
  cache.node(node.kind, buf)
}

///|
/// Returns a new `GreenNode` with the same children as `self` but with `kind`.
///
/// Short-circuits and returns `self` unchanged when `self.kind() == kind`.
/// When `cache` is provided, the resulting node is structurally interned.
pub fn GreenNode::with_kind(
  self : GreenNode,
  kind : SyntaxKind,
  cache? : NodeCache,
) -> GreenNode {
  if self.kind == kind {
    return self
  }
  match cache {
    Some(c) => intern_node_with_kind(c, self, kind)
    None => {
      let len = self.children.length()
      let mut h = hash_node_init(kind)
      for i in 0..<len {
        h = hash_u64_combine(h, self.children[i].hash64())
      }
      {
        kind,
        text_len: self.text_len,
        hash: hash_node_finish(h, len),
        children: self.children,
      }
    }
  }
}

///|
/// Returns a new `GreenNode` with the child at `index` replaced by `replacement`.
///
/// Leaves `self` unchanged and shares all unaffected sibling subtrees.
/// When `cache` is provided, the resulting node is structurally interned.
pub fn GreenNode::replace_child(
  self : GreenNode,
  index : Int32,
  replacement : GreenElement,
  cache? : NodeCache,
) -> GreenNode {
  let len = self.children.length()
  if index < 0 || index >= len {
    return self
  }
  match cache {
    Some(c) => intern_node_replace(c, self, index, replacement)
    None =>
      build_green_node_uninterned(self.kind, len, i => {
        if i == index {
          replacement
        } else {
          self.children[i].to_element()
        }
      })
  }
}

///|
/// Returns a new `GreenNode` with children in `[start, end)` replaced by `replacements`.
///
/// Out-of-bounds indices are clamped to `[0, children_count()]`.
/// When `cache` is provided, the resulting node is structurally interned.
pub fn GreenNode::splice_children(
  self : GreenNode,
  start : Int32,
  end : Int32,
  replacements : ArrayView[GreenElement],
  cache? : NodeCache,
) -> GreenNode {
  let len = self.children.length()
  let s = if start < 0 { 0 } else if start > len { len } else { start }
  let e = if end < s { s } else if end > len { len } else { end }
  let repl_len = replacements.length()
  let new_len = len - (e - s) + repl_len
  match cache {
    Some(c) => intern_node_splice(c, self, s, e, replacements)
    None =>
      build_green_node_uninterned(self.kind, new_len, i => {
        if i < s {
          self.children[i].to_element()
        } else if i < s + repl_len {
          replacements[i - s]
        } else {
          self.children[e + (i - s - repl_len)].to_element()
        }
      })
  }
}

///|
/// Returns a new `GreenNode` with `element` inserted at `index`.
pub fn GreenNode::insert_child(
  self : GreenNode,
  index : Int32,
  element : GreenElement,
  cache? : NodeCache,
) -> GreenNode {
  self.splice_children(index, index, [element], cache?)
}

///|
/// Returns a new `GreenNode` with the child at `index` removed.
pub fn GreenNode::remove_child(
  self : GreenNode,
  index : Int32,
  cache? : NodeCache,
) -> GreenNode {
  if index < 0 || index >= self.children.length() {
    return self
  }
  self.splice_children(index, index + 1, [], cache?)
}

///|
pub impl Eq for GreenNode with fn equal(self : GreenNode, other : GreenNode) -> Bool {
  if physical_equal(self, other) {
    return true
  }
  if self.hash != other.hash ||
    self.kind != other.kind ||
    self.text_len != other.text_len ||
    self.children.length() != other.children.length() {
    return false
  }
  for i in 0..<self.children.length() {
    if self.children[i] != other.children[i] {
      return false
    }
  }
  true
}

///|
pub impl Hash for GreenNode with fn hash_combine(
  self : GreenNode,
  hasher : Hasher,
) -> Unit {
  hasher.combine_uint64(self.hash)
}

///|
pub impl Show for GreenNode with fn output(self : GreenNode, logger : &Logger) -> Unit {
  self.write_text(logger)
}

///|
pub impl Debug for GreenNode with fn to_repr(self : GreenNode) -> Repr {
  let children_repr : Array[Repr] = Array(capacity=self.children.length())
  for i in 0..<self.children.length() {
    children_repr.push(Debug::to_repr(self.children[i]))
  }
  Repr::ctor("GreenNode", [
    (Some("kind"), Debug::to_repr(self.kind)),
    (Some("text_len"), Debug::to_repr(self.text_len)),
    (Some("children"), Repr::array(children_repr)),
  ])
}

///|
/// Cache hit/miss/eviction counters exposed by `NodeCache::stats()`.
#derive(Debug, Eq)
pub(all) struct CacheStats {
  token_hits : Int32
  token_misses : Int32
  node_hits : Int32
  node_misses : Int32
  evictions : Int32
}

///|
/// Returns the token cache hit ratio in `[0.0, 1.0]`, or `0.0` if no lookups occurred.
pub fn CacheStats::token_hit_rate(self : CacheStats) -> Double {
  let total = self.token_hits.to_int64() + self.token_misses.to_int64()
  if total <= 0L {
    0.0
  } else {
    self.token_hits.to_double() / total.to_double()
  }
}

///|
/// Returns the node cache hit ratio in `[0.0, 1.0]`, or `0.0` if no lookups occurred.
pub fn CacheStats::node_hit_rate(self : CacheStats) -> Double {
  let total = self.node_hits.to_int64() + self.node_misses.to_int64()
  if total <= 0L {
    0.0
  } else {
    self.node_hits.to_double() / total.to_double()
  }
}

///|
/// Bounded generational structural interning cache for `GreenToken` and
/// `GreenNode` instances.
///
/// Nodes are bucketed by precomputed 64-bit structural hash and verified for
/// exact structural equality on lookup, preventing hash-collision bugs and
/// avoiding `FixedArray` allocation on cache hits. When a generation reaches
/// `max_nodes` or `max_tokens` (unless `0` = unbounded), it rotates into a
/// previous-generation table; subsequent hits promote hot entries forward.
struct NodeCache {
  mut tokens : Map[(SyntaxKind, String), GreenToken]
  mut prev_tokens : Map[(SyntaxKind, String), GreenToken]
  mut nodes : Map[UInt64, Array[GreenNode]]
  mut prev_nodes : Map[UInt64, Array[GreenNode]]
  mut unique_nodes : Int32
  mut prev_unique_nodes : Int32
  max_nodes : Int32
  max_tokens : Int32
  mut token_hits : Int32
  mut token_misses : Int32
  mut node_hits : Int32
  mut node_misses : Int32
  mut evictions : Int32
}

///|
/// Creates an empty generational `NodeCache`.
///
/// Pass `max_nodes=0` or `max_tokens=0` for unbounded growth.
pub fn NodeCache::new(
  max_nodes~ : Int32 = 65536,
  max_tokens~ : Int32 = 16384,
) -> NodeCache {
  {
    tokens: Map([]),
    prev_tokens: Map([]),
    nodes: Map([]),
    prev_nodes: Map([]),
    unique_nodes: 0,
    prev_unique_nodes: 0,
    max_nodes: if max_nodes < 0 {
      0
    } else {
      max_nodes
    },
    max_tokens: if max_tokens < 0 {
      0
    } else {
      max_tokens
    },
    token_hits: 0,
    token_misses: 0,
    node_hits: 0,
    node_misses: 0,
    evictions: 0,
  }
}

///|
/// Drops all cached tokens and nodes while preserving configured capacity limits.
pub fn NodeCache::clear(self : NodeCache) -> Unit {
  self.evictions += self.unique_nodes +
    self.prev_unique_nodes +
    self.tokens.length() +
    self.prev_tokens.length()
  self.tokens = Map([])
  self.prev_tokens = Map([])
  self.nodes = Map([])
  self.prev_nodes = Map([])
  self.unique_nodes = 0
  self.prev_unique_nodes = 0
}

///|
fn NodeCache::maybe_rotate_tokens(self : NodeCache) -> Unit {
  if self.max_tokens > 0 && self.tokens.length() >= self.max_tokens {
    self.evictions += self.prev_tokens.length()
    self.prev_tokens = self.tokens
    self.tokens = Map([])
  }
}

///|
fn NodeCache::maybe_rotate_nodes(self : NodeCache) -> Unit {
  if self.max_nodes > 0 && self.unique_nodes >= self.max_nodes {
    self.evictions += self.prev_unique_nodes
    self.prev_nodes = self.nodes
    self.prev_unique_nodes = self.unique_nodes
    self.nodes = Map([])
    self.unique_nodes = 0
  }
}

///|
fn NodeCache::insert_node_current(
  self : NodeCache,
  hash : UInt64,
  node : GreenNode,
) -> Unit {
  match self.nodes.get(hash) {
    Some(bucket) => {
      for existing in bucket {
        if physical_equal(existing, node) || existing == node {
          return
        }
      }
      bucket.push(node)
      self.unique_nodes += 1
    }
    None => {
      self.nodes[hash] = [node]
      self.unique_nodes += 1
    }
  }
}

///|
/// Interns a `(kind, text)` token, reusing an identical `GreenToken` if cached.
pub fn NodeCache::token(
  self : NodeCache,
  kind : SyntaxKind,
  text : String,
) -> GreenToken {
  let key = (kind, text)
  match self.tokens.get(key) {
    Some(tok) => {
      self.token_hits += 1
      return tok
    }
    None => ()
  }
  match self.prev_tokens.get(key) {
    Some(tok) => {
      self.token_hits += 1
      self.prev_tokens.remove(key)
      self.maybe_rotate_tokens()
      self.tokens[key] = tok
      tok
    }
    None => {
      self.token_misses += 1
      self.maybe_rotate_tokens()
      let tok = GreenToken::new(kind, text)
      self.tokens[key] = tok
      tok
    }
  }
}

///|
priv struct BucketMatch {
  idx : Int32
  node : GreenNode
}

///|
fn find_matching_node_in_view(
  bucket : Array[GreenNode],
  kind : SyntaxKind,
  total_len : TextSize,
  elements : ArrayView[GreenElement],
) -> BucketMatch? {
  let count = elements.length()
  for idx in 0..<bucket.length() {
    let cand = bucket[idx]
    if cand.kind == kind &&
      cand.text_len == total_len &&
      cand.children.length() == count {
      let mut matched = true
      for i in 0..<count {
        if !green_child_matches_element(cand.children[i], elements[i]) {
          matched = false
          break
        }
      }
      if matched {
        return Some({ idx, node: cand, })
      }
    }
  }
  None
}

///|
fn NodeCache::remove_prev_node_at(
  self : NodeCache,
  hash : UInt64,
  bucket : Array[GreenNode],
  idx : Int32,
) -> Unit {
  let last = bucket.length() - 1
  if idx != last {
    bucket[idx] = bucket[last]
  }
  let _ = bucket.pop()
  if bucket.is_empty() {
    self.prev_nodes.remove(hash)
  }
  self.prev_unique_nodes -= 1
}

///|
/// Interns a `GreenNode` from `elements` with zero intermediate `Array` copy,
/// reusing any structurally identical cached node.
pub fn NodeCache::node(
  self : NodeCache,
  kind : SyntaxKind,
  elements : ArrayView[GreenElement],
) -> GreenNode {
  let fp = hash_node_elements64(kind, elements)
  let hash = fp.hash
  let total_len = fp.text_len
  match self.nodes.get(hash) {
    Some(bucket) =>
      match find_matching_node_in_view(bucket, kind, total_len, elements) {
        Some(matched) => {
          self.node_hits += 1
          return matched.node
        }
        None => ()
      }
    None => ()
  }
  match self.prev_nodes.get(hash) {
    Some(bucket) =>
      match find_matching_node_in_view(bucket, kind, total_len, elements) {
        Some(matched) => {
          self.node_hits += 1
          self.remove_prev_node_at(hash, bucket, matched.idx)
          self.maybe_rotate_nodes()
          self.insert_node_current(hash, matched.node)
          return matched.node
        }
        None => ()
      }
    None => ()
  }
  self.node_misses += 1
  self.maybe_rotate_nodes()
  let node : GreenNode = {
    kind,
    text_len: total_len,
    hash,
    children: build_green_children_from_view(elements),
  }
  self.insert_node_current(hash, node)
  node
}

///|
/// Returns the number of distinct cached `GreenToken`s in the active generation.
pub fn NodeCache::token_count(self : NodeCache) -> Int32 {
  self.tokens.length()
}

///|
/// Returns the number of distinct cached `GreenNode`s in the active generation.
pub fn NodeCache::node_count(self : NodeCache) -> Int32 {
  self.unique_nodes
}

///|
/// Returns the total number of distinct cached `GreenToken`s across both generations.
pub fn NodeCache::total_token_count(self : NodeCache) -> Int32 {
  self.tokens.length() + self.prev_tokens.length()
}

///|
/// Returns the total number of distinct cached `GreenNode`s across both generations.
pub fn NodeCache::total_node_count(self : NodeCache) -> Int32 {
  self.unique_nodes + self.prev_unique_nodes
}

///|
/// Resets hit, miss, and eviction counters to `0` while keeping cached entries.
pub fn NodeCache::reset_stats(self : NodeCache) -> Unit {
  self.token_hits = 0
  self.token_misses = 0
  self.node_hits = 0
  self.node_misses = 0
  self.evictions = 0
}

///|
/// Returns cache hit/miss/eviction counters.
pub fn NodeCache::stats(self : NodeCache) -> CacheStats {
  {
    token_hits: self.token_hits,
    token_misses: self.token_misses,
    node_hits: self.node_hits,
    node_misses: self.node_misses,
    evictions: self.evictions,
  }
}

///|
/// Opaque marker into a `GreenNodeBuilder`'s child buffer for retroactive
/// `start_node_at` wrapping.
#derive(Debug, Eq)
struct Checkpoint {
  child_idx : Int32
  scope_id : UInt64
  epoch : UInt64
}

///|
priv struct ParentFrame {
  kind : SyntaxKind
  first_child : Int32
  scope_id : UInt64
  from_checkpoint_scope : UInt64?
}

///|
/// Incremental bottom-up builder for Green Trees with structural interning,
/// subtree reuse (`reuse_node`/`reuse_token`), and retroactive
/// `checkpoint()` / `start_node_at()` wrapping.
struct GreenNodeBuilder {
  cache : NodeCache
  parents : Array[ParentFrame]
  children : Array[GreenElement]
  slot_epochs : Array[UInt64]
  mut next_scope_id : UInt64
  mut root_scope_id : UInt64
  mut next_epoch : UInt64
}

///|
/// Creates a `GreenNodeBuilder` with a fresh `NodeCache`.
pub fn GreenNodeBuilder::new() -> GreenNodeBuilder {
  {
    cache: NodeCache::new(),
    parents: [],
    children: [],
    slot_epochs: [0UL],
    next_scope_id: 1UL,
    root_scope_id: 0UL,
    next_epoch: 1UL,
  }
}

///|
/// Creates a `GreenNodeBuilder` reusing an existing `NodeCache`.
pub fn GreenNodeBuilder::with_cache(cache : NodeCache) -> GreenNodeBuilder {
  {
    cache,
    parents: [],
    children: [],
    slot_epochs: [0UL],
    next_scope_id: 1UL,
    root_scope_id: 0UL,
    next_epoch: 1UL,
  }
}

///|
fn GreenNodeBuilder::push_child(
  self : GreenNodeBuilder,
  element : GreenElement,
) -> Unit {
  self.children.push(element)
  let ep = self.next_epoch
  self.next_epoch += 1UL
  self.slot_epochs.push(ep)
}

///|
/// Resets all in-progress nodes and buffered children while retaining the
/// underlying `NodeCache`. Invalidates any previously issued `Checkpoint`s.
pub fn GreenNodeBuilder::clear(self : GreenNodeBuilder) -> Unit {
  self.parents.clear()
  self.children.clear()
  self.slot_epochs.clear()
  let ep = self.next_epoch
  self.next_epoch += 1UL
  self.slot_epochs.push(ep)
  self.root_scope_id = self.next_scope_id
  self.next_scope_id += 1UL
}

///|
/// Returns the number of currently open interior nodes on the builder stack.
pub fn GreenNodeBuilder::current_depth(self : GreenNodeBuilder) -> Int32 {
  self.parents.length()
}

///|
/// Records a checkpoint at the current position for later `start_node_at`.
pub fn GreenNodeBuilder::checkpoint(self : GreenNodeBuilder) -> Checkpoint {
  let depth = self.parents.length()
  let scope_id = if depth == 0 {
    self.root_scope_id
  } else {
    self.parents[depth - 1].scope_id
  }
  let child_idx = self.children.length()
  { child_idx, scope_id, epoch: self.slot_epochs[child_idx], }
}

///|
/// Begins a new interior node of `kind`.
pub fn GreenNodeBuilder::start_node(
  self : GreenNodeBuilder,
  kind : SyntaxKind,
) -> Unit {
  let id = self.next_scope_id
  self.next_scope_id += 1UL
  self.parents.push({
    kind,
    first_child: self.children.length(),
    scope_id: id,
    from_checkpoint_scope: None,
  })
}

///|
/// Retroactively wraps all elements emitted since `checkpoint` inside a new
/// node of `kind`.
///
/// Multiple `start_node_at` calls at the same checkpoint nest inside earlier
/// ones. Aborts if `checkpoint` belongs to a closed or cleared scope, was
/// swallowed by wrapping an earlier checkpoint in the same scope, or exceeds
/// the current buffer.
pub fn GreenNodeBuilder::start_node_at(
  self : GreenNodeBuilder,
  checkpoint : Checkpoint,
  kind : SyntaxKind,
) -> Unit {
  let target = checkpoint.child_idx
  if target < 0 ||
    target > self.children.length() ||
    self.slot_epochs[target] != checkpoint.epoch {
    abort("invalid or stale checkpoint passed to start_node_at")
  }
  let (scope_depth, scope_first) = if checkpoint.scope_id == self.root_scope_id {
    (0, 0)
  } else {
    let mut found_idx = -1
    for i in 0..<self.parents.length() {
      if self.parents[i].scope_id == checkpoint.scope_id {
        found_idx = i
        break
      }
    }
    if found_idx < 0 {
      abort("invalid or stale checkpoint passed to start_node_at")
    }
    (found_idx + 1, self.parents[found_idx].first_child)
  }
  if target < scope_first {
    abort("invalid or stale checkpoint passed to start_node_at")
  }
  let mut idx = self.parents.length()
  while idx > scope_depth {
    let frame = self.parents[idx - 1]
    if frame.first_child < target ||
      (
        frame.first_child == target &&
        frame.from_checkpoint_scope == Some(checkpoint.scope_id)
      ) {
      break
    }
    idx -= 1
  }
  let id = self.next_scope_id
  self.next_scope_id += 1UL
  self.parents.insert(idx, {
    kind,
    first_child: target,
    scope_id: id,
    from_checkpoint_scope: Some(checkpoint.scope_id),
  })
}

///|
/// Appends an interned leaf token.
pub fn GreenNodeBuilder::token(
  self : GreenNodeBuilder,
  kind : SyntaxKind,
  text : String,
) -> Unit {
  let tok = self.cache.token(kind, text)
  self.push_child(GreenElement::Token(tok))
}

///|
/// Reuses an existing immutable `GreenNode` subtree verbatim for incremental reparsing.
pub fn GreenNodeBuilder::reuse_node(
  self : GreenNodeBuilder,
  node : GreenNode,
) -> Unit {
  self.push_child(GreenElement::Node(node))
}

///|
/// Reuses an existing immutable `GreenToken` verbatim for incremental reparsing.
pub fn GreenNodeBuilder::reuse_token(
  self : GreenNodeBuilder,
  token : GreenToken,
) -> Unit {
  self.push_child(GreenElement::Token(token))
}

///|
/// Reuses an existing immutable `GreenElement` verbatim for incremental reparsing.
pub fn GreenNodeBuilder::reuse_element(
  self : GreenNodeBuilder,
  element : GreenElement,
) -> Unit {
  self.push_child(element)
}

///|
/// Closes the innermost open node, interning it in a single forward pass.
/// Aborts if no node is currently open.
pub fn GreenNodeBuilder::finish_node(self : GreenNodeBuilder) -> Unit {
  let frame = match self.parents.pop() {
    Some(f) => f
    None => abort("finish_node called without matching start_node")
  }
  let first_idx = frame.first_child
  let end_idx = self.children.length()
  let node = self.cache.node(frame.kind, self.children[first_idx:end_idx])
  self.children.truncate(first_idx)
  self.slot_epochs.truncate(first_idx + 1)
  self.push_child(GreenElement::Node(node))
}

///|
/// Finishes building and returns both the root `GreenNode` and the `NodeCache`
/// so subsequent parses can share interned tokens and nodes.
/// Aborts if open nodes remain or if the builder does not hold a single root `GreenNode`.
pub fn GreenNodeBuilder::finish_with_cache(
  self : GreenNodeBuilder,
) -> (GreenNode, NodeCache) {
  if !self.parents.is_empty() {
    abort("finish called with \{self.parents.length()} unclosed node(s)")
  }
  if self.children.length() != 1 {
    abort(
      "finish expected exactly one root node, got \{self.children.length()}",
    )
  }
  match self.children[0] {
    Node(root) => {
      let _ = self.children.pop()
      self.slot_epochs.clear()
      let ep = self.next_epoch
      self.next_epoch += 1UL
      self.slot_epochs.push(ep)
      self.root_scope_id = self.next_scope_id
      self.next_scope_id += 1UL
      (root, self.cache)
    }
    Token(_) => abort("finish expected root element to be a GreenNode")
  }
}

///|
/// Finishes building and returns the root `GreenNode`.
/// Aborts if open nodes remain or if the builder does not hold a single root `GreenNode`.
pub fn GreenNodeBuilder::finish(self : GreenNodeBuilder) -> GreenNode {
  let (root, _) = self.finish_with_cache()
  root
}
