import Foundation

extension Presentation {
    /// Editing the written order first copies it, keeping the source sections intact.
    @discardableResult
    mutating func makeArrangement(_ ids: [UUID]) -> Int {
        let names = Set(arrangements.map { $0.name.lowercased() })
        var name = "Default"
        var number = 2
        while names.contains(name.lowercased()) {
            name = "Arrangement \(number)"
            number += 1
        }
        let a = Arrangement(name: name, groupIDs: ids)
        arrangements.append(a)
        arrangementID = a.id
        return arrangements.count - 1
    }

    private mutating func editableArrangement() -> Int {
        if let i = arrangements.firstIndex(where: { $0.id == arrangementID }) { return i }
        return makeArrangement(groups.map(\.id))
    }

    /// Positions refer to gaps in the row, including the gap after its last chip.
    @discardableResult
    mutating func insertArrangementSection(_ id: UUID, from: Int? = nil, at position: Int) -> Bool {
        guard groups.contains(where: { $0.id == id }) else { return false }
        let current = arrangements.first(where: { $0.id == arrangementID })?.groupIDs ?? groups.map(\.id)
        if let from {
            guard current.indices.contains(from), current[from] == id else { return false }
            if position == from || position == from + 1 { return false }
        }
        let ai = editableArrangement()
        var ids = arrangements[ai].groupIDs
        var position = min(max(0, position), ids.count)
        if let from {
            ids.remove(at: from)
            if from < position { position -= 1 }
        }
        ids.insert(id, at: position)
        arrangements[ai].groupIDs = ids
        return true
    }

    mutating func removeArrangementSection(at position: Int) {
        let current = arrangements.first(where: { $0.id == arrangementID })?.groupIDs ?? groups.map(\.id)
        guard current.indices.contains(position) else { return }
        let ai = editableArrangement()
        arrangements[ai].groupIDs.remove(at: position)
    }
}
