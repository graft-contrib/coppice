///|
priv enum EditorOp {
  Replace(Array[GreenElement])
  Delete
  InsertBefore(Array[GreenElement])
  InsertAfter(Array[GreenElement])
}

///|
priv struct EditorEntry {
  path : Array[Int32]?
  range : TextRange
  op : EditorOp
}

///|
priv struct TrieOp {
  op : EditorOp
  range : TextRange
}

///|
priv struct EditTrieNode {
  ops : Array[TrieOp]
  children : Map[Int32, EditTrieNode]
}

///|
fn EditTrieNode::new() -> EditTrieNode {
  { ops: [], children: Map([]), }
}

///|
fn EditTrieNode::mutating_range(self : EditTrieNode) -> TextRange? {
  for entry in self.ops {
    if is_mutating_op(entry.op) {
      return Some(entry.range)
    }
  }
  None
}

///|
fn path_from_doc_root(elem : SyntaxElement) -> (SyntaxNode, Array[Int32]) {
  let rev : Array[Int32] = []
  let mut curr = elem
  let doc_root : SyntaxNode = for ;; {
    match curr.parent() {
      None =>
        match curr {
          SyntaxElement::Node(n) => break n
          SyntaxElement::Token(t) => break t.parent()
        }
      Some(p) => {
        rev.push(curr.index())
        curr = SyntaxElement::Node(p)
      }
    }
  }
  let out : Array[Int32] = Array(capacity=rev.length())
  let mut i = rev.length() - 1
  while i >= 0 {
    out.push(rev[i])
    i -= 1
  }
  (doc_root, out)
}

///|
/// Batch multi-edit rewriter anchored to a Red Tree `root`.
///
/// Uses an integer-indexed edit trie for `O(E * depth)` conflict validation
/// and skips untouched subtrees in `O(1)` during a single bottom-up rebuild
/// (with optional `NodeCache` re-interning).
struct SyntaxEditor {
  root : SyntaxNode
  doc_root : SyntaxNode
  root_path : Array[Int32]
  entries : Array[EditorEntry]
}

///|
/// Creates a new `SyntaxEditor` targeting `root`.
pub fn SyntaxEditor::new(root : SyntaxNode) -> SyntaxEditor {
  let (doc_root, root_path) = path_from_doc_root(SyntaxElement::Node(root))
  { root, doc_root, root_path, entries: [], }
}

///|
/// Returns `true` when no edits have been queued.
pub fn SyntaxEditor::is_empty(self : SyntaxEditor) -> Bool {
  self.entries.is_empty()
}

///|
/// Returns the number of queued edits.
pub fn SyntaxEditor::edit_count(self : SyntaxEditor) -> Int32 {
  self.entries.length()
}

///|
/// Clears all queued edits while keeping the editor's target root.
pub fn SyntaxEditor::clear(self : SyntaxEditor) -> Unit {
  self.entries.clear()
}

///|
fn SyntaxEditor::element_path_from_root(
  self : SyntaxEditor,
  elem : SyntaxElement,
) -> Array[Int32]? {
  match elem {
    SyntaxElement::Node(n) if physical_equal(n, self.root) => return Some([])
    _ => ()
  }
  let (elem_doc_root, elem_path) = path_from_doc_root(elem)
  if !physical_equal(elem_doc_root, self.doc_root) {
    return None
  }
  let prefix_len = self.root_path.length()
  if elem_path.length() < prefix_len {
    return None
  }
  for i in 0..<prefix_len {
    if elem_path[i] != self.root_path[i] {
      return None
    }
  }
  let suffix_len = elem_path.length() - prefix_len
  let out : Array[Int32] = Array(capacity=suffix_len)
  for i in prefix_len..<elem_path.length() {
    out.push(elem_path[i])
  }
  Some(out)
}

///|
/// Queues replacing `target` element with zero or more `replacements`.
pub fn SyntaxEditor::replace_with_many(
  self : SyntaxEditor,
  target : SyntaxElement,
  replacements : ArrayView[GreenElement],
) -> Unit {
  let buf : Array[GreenElement] = Array(capacity=replacements.length())
  for el in replacements {
    buf.push(el)
  }
  self.entries.push({
    path: self.element_path_from_root(target),
    range: target.text_range(),
    op: EditorOp::Replace(buf),
  })
}

///|
/// Queues replacing `target` element with `replacement`.
pub fn SyntaxEditor::replace(
  self : SyntaxEditor,
  target : SyntaxElement,
  replacement : GreenElement,
) -> Unit {
  self.entries.push({
    path: self.element_path_from_root(target),
    range: target.text_range(),
    op: EditorOp::Replace([replacement]),
  })
}

///|
/// Queues deleting `target` element from its parent.
pub fn SyntaxEditor::delete(
  self : SyntaxEditor,
  target : SyntaxElement,
) -> Unit {
  self.entries.push({
    path: self.element_path_from_root(target),
    range: target.text_range(),
    op: EditorOp::Delete,
  })
}

///|
/// Queues inserting `elements` immediately before `anchor`.
pub fn SyntaxEditor::insert_before(
  self : SyntaxEditor,
  anchor : SyntaxElement,
  elements : ArrayView[GreenElement],
) -> Unit {
  let buf : Array[GreenElement] = Array(capacity=elements.length())
  for el in elements {
    buf.push(el)
  }
  self.entries.push({
    path: self.element_path_from_root(anchor),
    range: TextRange::empty(anchor.text_range().start()),
    op: EditorOp::InsertBefore(buf),
  })
}

///|
/// Queues inserting `elements` immediately after `anchor`.
pub fn SyntaxEditor::insert_after(
  self : SyntaxEditor,
  anchor : SyntaxElement,
  elements : ArrayView[GreenElement],
) -> Unit {
  let buf : Array[GreenElement] = Array(capacity=elements.length())
  for el in elements {
    buf.push(el)
  }
  self.entries.push({
    path: self.element_path_from_root(anchor),
    range: TextRange::empty(anchor.text_range().end()),
    op: EditorOp::InsertAfter(buf),
  })
}

///|
fn is_mutating_op(op : EditorOp) -> Bool {
  match op {
    Replace(_) | Delete => true
    InsertBefore(_) | InsertAfter(_) => false
  }
}

///|
fn find_any_descendant_range(node : EditTrieNode) -> TextRange? {
  for _, child in node.children {
    if !child.ops.is_empty() {
      return Some(child.ops[0].range)
    }
    match find_any_descendant_range(child) {
      Some(r) => return Some(r)
      None => ()
    }
  }
  None
}

///|
fn insert_entry_into_trie(
  root_trie : EditTrieNode,
  path : Array[Int32],
  range : TextRange,
  op : EditorOp,
) -> Unit raise CoppiceError {
  let mut cur = root_trie
  let mut mut_conflict : TextRange? = None
  for step in path {
    match cur.mutating_range() {
      Some(r) => {
        mut_conflict = Some(r)
        break
      }
      None => ()
    }
    let next = match cur.children.get(step) {
      Some(existing) => existing
      None => {
        let created = EditTrieNode::new()
        cur.children[step] = created
        created
      }
    }
    cur = next
  }
  if mut_conflict is Some(anc_range) {
    raise OverlappingEdits(anc_range, range)
  }
  if is_mutating_op(op) {
    match cur.mutating_range() {
      Some(existing_range) => raise OverlappingEdits(existing_range, range)
      None => ()
    }
    match find_any_descendant_range(cur) {
      Some(desc_range) => raise OverlappingEdits(range, desc_range)
      None => ()
    }
  }
  cur.ops.push({ op, range, })
}

///|
fn rebuild_with_trie(
  node : GreenNode,
  trie : EditTrieNode,
  cache : NodeCache?,
) -> GreenNode {
  if trie.children.is_empty() {
    return node
  }
  let count = node.children_count()
  let mut modified = false
  let next_children : Array[GreenElement] = Array(capacity=count)

  for i in 0..<count {
    let ch = node.child_at(i).unwrap()
    match trie.children.get(i) {
      None => next_children.push(ch.to_element())
      Some(child_trie) => {
        let mut before_list : Array[GreenElement]? = None
        let mut after_list : Array[GreenElement]? = None
        let mut replaced : Array[GreenElement]? = None
        let mut deleted = false

        for entry in child_trie.ops {
          match entry.op {
            InsertBefore(els) =>
              if !els.is_empty() {
                match before_list {
                  Some(existing) =>
                    for el in els {
                      existing.push(el)
                    }
                  None => {
                    let copy : Array[GreenElement] = Array(
                      capacity=els.length(),
                    )
                    for el in els {
                      copy.push(el)
                    }
                    before_list = Some(copy)
                  }
                }
              }
            InsertAfter(els) =>
              if !els.is_empty() {
                match after_list {
                  Some(existing) =>
                    for el in els {
                      existing.push(el)
                    }
                  None => {
                    let copy : Array[GreenElement] = Array(
                      capacity=els.length(),
                    )
                    for el in els {
                      copy.push(el)
                    }
                    after_list = Some(copy)
                  }
                }
              }
            Replace(els) => replaced = Some(els)
            Delete => deleted = true
          }
        }

        match before_list {
          Some(els) => {
            modified = true
            for el in els {
              next_children.push(el)
            }
          }
          None => ()
        }

        if deleted {
          modified = true
        } else {
          match replaced {
            Some(els) => {
              modified = true
              for el in els {
                next_children.push(el)
              }
            }
            None =>
              match ch {
                GreenChild::Token(token~, ..) =>
                  next_children.push(GreenElement::Token(token))
                GreenChild::Node(node=child_node, ..) => {
                  let updated_child = rebuild_with_trie(
                    child_node, child_trie, cache,
                  )
                  if !physical_equal(updated_child, child_node) {
                    modified = true
                  }
                  next_children.push(GreenElement::Node(updated_child))
                }
              }
          }
        }

        match after_list {
          Some(els) => {
            modified = true
            for el in els {
              next_children.push(el)
            }
          }
          None => ()
        }
      }
    }
  }

  if !modified {
    return node
  }
  match cache {
    Some(c) => c.node(node.kind(), next_children)
    None => GreenNode::new(node.kind(), next_children)
  }
}

///|
/// Validates and applies all queued edits in `O(E * depth)` plus one bottom-up
/// rebuild visiting only modified spines, returning the updated root `GreenNode`.
///
/// Raises `CoppiceError::ForeignElement` if any target does not belong to the
/// editor's subtree, `CoppiceError::InvalidRootEdit` if an edit attempts an
/// invalid root-level change (inserting siblings around the root, deleting the
/// root, or replacing the root with a token or non-singleton slice), or
/// `CoppiceError::OverlappingEdits` if edits conflict.
pub fn SyntaxEditor::finish(
  self : SyntaxEditor,
  cache? : NodeCache,
) -> GreenNode raise CoppiceError {
  if self.entries.is_empty() {
    return self.root.green()
  }
  let root_trie = EditTrieNode::new()
  for entry in self.entries {
    guard entry.path is Some(path) else { raise ForeignElement }
    insert_entry_into_trie(root_trie, path, entry.range, entry.op)
  }

  if !root_trie.ops.is_empty() {
    for entry in root_trie.ops {
      match entry.op {
        InsertBefore(_) | InsertAfter(_) => raise InvalidRootEdit
        _ => ()
      }
    }
    match root_trie.ops[0].op {
      Replace(els) =>
        if els.length() == 1 {
          match els[0] {
            GreenElement::Node(n) => return n
            GreenElement::Token(_) => raise InvalidRootEdit
          }
        } else {
          raise InvalidRootEdit
        }
      Delete | InsertBefore(_) | InsertAfter(_) => raise InvalidRootEdit
    }
  }

  rebuild_with_trie(self.root.green(), root_trie, cache)
}
