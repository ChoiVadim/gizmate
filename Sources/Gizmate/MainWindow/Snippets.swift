import Combine
import Foundation

enum SnippetKind: String, Codable, CaseIterable {
    case snippet
    case dictionaryTerm
}

struct Snippet: Codable, Identifiable, Equatable {
    let id: UUID
    var kind: SnippetKind
    var trigger: String
    var value: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        kind: SnippetKind = .snippet,
        trigger: String = "",
        value: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.trigger = trigger
        self.value = kind == .dictionaryTerm ? "" : value
        self.createdAt = createdAt
    }

    var isUsable: Bool {
        let trigger = trigger.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .snippet:
            return !trigger.isEmpty && !value.isEmpty
        case .dictionaryTerm:
            return !trigger.isEmpty
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case trigger
        case value
        case createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        trigger = try container.decode(String.self, forKey: .trigger)
        value = try container.decode(String.self, forKey: .value)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        if let kind = try container.decodeIfPresent(SnippetKind.self, forKey: .kind) {
            self.kind = kind
        } else {
            self.kind = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? .dictionaryTerm
                : .snippet
        }
        if self.kind == .dictionaryTerm {
            value = ""
        }
    }
}

@MainActor
final class SnippetsStore: ObservableObject {
    @Published private(set) var snippets: [Snippet] = []
    var onChange: (() -> Void)?

    private static let defaultsKey = "snippets"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    @discardableResult
    func add(kind: SnippetKind) -> Snippet {
        let snippet = Snippet(kind: kind)
        snippets.append(snippet)
        save()
        onChange?()
        return snippet
    }

    func update(_ id: UUID, trigger: String? = nil, value: String? = nil) {
        guard let idx = snippets.firstIndex(where: { $0.id == id }) else { return }
        if let trigger { snippets[idx].trigger = trigger }
        if let value {
            snippets[idx].value = snippets[idx].kind == .dictionaryTerm ? "" : value
        }
        save()
        onChange?()
    }

    func delete(_ id: UUID) {
        snippets.removeAll { $0.id == id }
        save()
        onChange?()
    }

    func usableSnippets() -> [Snippet] {
        snippets.filter(\.isUsable)
    }

    private func load() {
        guard let data = defaults.data(forKey: Self.defaultsKey),
              let decoded = try? JSONDecoder().decode([Snippet].self, from: data)
        else { return }
        snippets = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(snippets) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
