actor ExclusiveTaskGroupRegistry {
  private struct Key: Hashable {
    let owner: ObjectIdentifier
    let name: String
  }

  private final class Entry {
    weak var storage: _ExclusiveTaskStorage?

    init(storage: _ExclusiveTaskStorage) {
      self.storage = storage
    }
  }

  static let shared = ExclusiveTaskGroupRegistry()
  private var entries: [Key: Entry] = [:]

  func storage(for owner: ObjectIdentifier, named name: String) -> _ExclusiveTaskStorage {
    entries = entries.filter { $0.value.storage != nil }

    let key = Key(owner: owner, name: name)
    if let entry = entries[key], let storage = entry.storage {
      return storage
    }

    let storage = _ExclusiveTaskStorage()
    entries[key] = Entry(storage: storage)
    return storage
  }
}
