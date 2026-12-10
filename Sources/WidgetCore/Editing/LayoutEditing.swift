import Foundation

/// Where an element sits in a layout: the child index to follow at each level. `[]` is the whole layout.
/// The single child of a `list` (its `item`) has index 0.
public typealias LayoutPath = [Int]

extension LayoutNode {
    /// The elements directly inside this one.
    public var children: [LayoutNode] {
        switch kind {
        case .vstack(let s), .hstack(let s): return s.children
        case .zstack(let s): return s.children
        case .list(let s): return [s.item]
        default: return []
        }
    }

    /// Whether more elements can be put inside it.
    public var acceptsChildren: Bool {
        switch kind {
        case .vstack, .hstack, .zstack: return true
        default: return false
        }
    }

    private mutating func setChildren(_ new: [LayoutNode]) {
        switch kind {
        case .vstack(var s): s.children = new; kind = .vstack(s)
        case .hstack(var s): s.children = new; kind = .hstack(s)
        case .zstack(var s): s.children = new; kind = .zstack(s)
        case .list(var s):
            if let first = new.first { s.item = first; kind = .list(s) }
        default: break
        }
    }

    public func node(at path: LayoutPath) -> LayoutNode? {
        guard let first = path.first else { return self }
        let inside = children
        guard inside.indices.contains(first) else { return nil }
        return inside[first].node(at: Array(path.dropFirst()))
    }

    /// Changes the element at `path`. Does nothing if there is none.
    public mutating func update(at path: LayoutPath, _ change: (inout LayoutNode) -> Void) {
        guard let first = path.first else { return change(&self) }
        var inside = children
        guard inside.indices.contains(first) else { return }
        inside[first].update(at: Array(path.dropFirst()), change)
        setChildren(inside)
    }

    /// Adds `new` next to the selected element: inside it if it is a row, column or layers, otherwise
    /// right after it. An element that has no room for a neighbor (the whole layout, or the item of a
    /// list) is first put in a column together with the new one.
    /// - Returns: Where `new` ended up.
    @discardableResult
    public mutating func insert(_ new: LayoutNode, at selection: LayoutPath) -> LayoutPath {
        guard let selected = node(at: selection) else { return insert(new, at: []) }
        if selected.acceptsChildren {
            update(at: selection) { $0.setChildren($0.children + [new]) }
            return selection + [selected.children.count]
        }
        if let index = selection.last, let parent = node(at: Array(selection.dropLast())), parent.acceptsChildren {
            let parentPath = Array(selection.dropLast())
            update(at: parentPath) { node in
                var inside = node.children
                inside.insert(new, at: index + 1)
                node.setChildren(inside)
            }
            return parentPath + [index + 1]
        }
        update(at: selection) { node in
            // The column takes over the look of the panel, so the background still surrounds everything.
            var old = node
            let style = selection.isEmpty ? old.style : Style()
            if selection.isEmpty { old.style = Style() }
            node = LayoutNode(.vstack(StackSpec(spacing: 6, children: [old, new])), style: style)
        }
        return selection + [1]
    }

    /// Whether the element can be removed: not the whole layout, and not the item a list needs.
    public func canRemove(at path: LayoutPath) -> Bool {
        guard !path.isEmpty, node(at: path) != nil else { return false }
        return node(at: Array(path.dropLast()))?.acceptsChildren == true
    }

    /// - Returns: What to select next: the element that took its place, or the one it was in.
    @discardableResult
    public mutating func remove(at path: LayoutPath) -> LayoutPath {
        guard canRemove(at: path), let index = path.last else { return path }
        let parentPath = Array(path.dropLast())
        var remaining = 0
        update(at: parentPath) { node in
            var inside = node.children
            inside.remove(at: index)
            remaining = inside.count
            node.setChildren(inside)
        }
        return remaining == 0 ? parentPath : parentPath + [Swift.min(index, remaining - 1)]
    }

    /// Whether the element can move `offset` places among its neighbors (-1 is earlier).
    public func canMove(at path: LayoutPath, by offset: Int) -> Bool {
        guard canRemove(at: path), let index = path.last,
              let parent = node(at: Array(path.dropLast())) else { return false }
        return parent.children.indices.contains(index + offset)
    }

    /// - Returns: Where the element is now.
    @discardableResult
    public mutating func move(at path: LayoutPath, by offset: Int) -> LayoutPath {
        guard canMove(at: path, by: offset), let index = path.last else { return path }
        let parentPath = Array(path.dropLast())
        update(at: parentPath) { node in
            var inside = node.children
            inside.swapAt(index, index + offset)
            node.setChildren(inside)
        }
        return parentPath + [index + offset]
    }

    /// Every element with its path, parents before children, for showing the layout as a list.
    public var outline: [(path: LayoutPath, node: LayoutNode)] {
        func walk(_ node: LayoutNode, _ path: LayoutPath) -> [(path: LayoutPath, node: LayoutNode)] {
            [(path, node)] + node.children.enumerated().flatMap { walk($0.element, path + [$0.offset]) }
        }
        return walk(self, [])
    }
}
