//
//  Stores.swift
//  Heat Line
//
//  Three files, three different write policies, for three different reasons.
//
//    heat.json      Application Support   debounced 400 ms, encoded off-main
//    session.json   Application Support   IMMEDIATE and synchronous
//    <key>.json     Caches                on every successful fetch
//
//  session.json is deliberately exempt from the debounce rule that governs
//  everything else, and this is the one place in the app where that is correct:
//  a 400 ms window is exactly where a crash or a jetsam kill loses the running
//  schedule, and losing the running schedule is a safety event, not a data
//  inconvenience. It is about 4 KB and it is written perhaps twice an hour.
//
//  Durable user data lives in Application Support. The weather cache lives in
//  Caches, because it is regenerable and the system may reclaim it.
//

import Foundation

enum HLFiles {
    static let folderName = "HeatLine"

    static func applicationSupportDirectory() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                                  in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func conditionsCacheDirectory() -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory,
                                                  in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent("conditions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var documentFile: URL? {
        applicationSupportDirectory()?.appendingPathComponent("heat.json")
    }

    static var sessionFile: URL? {
        applicationSupportDirectory()?.appendingPathComponent("session.json")
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.withoutEscapingSlashes]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

// MARK: - The main document

@MainActor
final class HeatStore {
    private var pending: Task<Void, Never>?
    private let debounce: UInt64 = 400_000_000   // 400 ms

    /// Synchronous by design. The file is well under 100 KB, and rendering the
    /// first frame straight from disk removes the empty-then-populate flash an
    /// async load guarantees. G3's "encode off the main thread" governs writes,
    /// which is where the cost actually is.
    func load() -> HeatDocument {
        guard let url = HLFiles.documentFile,
              let data = try? Data(contentsOf: url),
              let document = try? HLFiles.decoder.decode(HeatDocument.self, from: data)
        else { return HeatDocument() }
        return document
    }

    func scheduleSave(_ document: HeatDocument) {
        pending?.cancel()
        let snapshot = document      // value type: safe to hand off
        pending = Task { [debounce] in
            try? await Task.sleep(nanoseconds: debounce)
            guard !Task.isCancelled else { return }
            await HeatStore.write(snapshot)
        }
    }

    /// Called on every `scenePhase != .active`.
    func flush(_ document: HeatDocument) async {
        pending?.cancel()
        pending = nil
        await HeatStore.write(document)
    }

    private static func write(_ document: HeatDocument) async {
        await Task.detached(priority: .utility) {
            guard let url = HLFiles.documentFile else { return }
            var doc = document
            doc.schemaVersion = HeatDocument.currentSchemaVersion
            guard let data = try? HLFiles.encoder.encode(doc) else { return }
            try? data.write(to: url, options: .atomic)
        }.value
    }

    func wipe() {
        pending?.cancel()
        pending = nil
        if let url = HLFiles.documentFile { try? FileManager.default.removeItem(at: url) }
    }
}

// MARK: - The running session

/// Immediate, synchronous writes. See the file header for why this one differs.
enum SessionStore {
    static func load() -> PhaseSchedule? {
        guard let url = HLFiles.sessionFile,
              let data = try? Data(contentsOf: url) else { return nil }
        return try? HLFiles.decoder.decode(PhaseSchedule.self, from: data)
    }

    static func save(_ schedule: PhaseSchedule) {
        guard let url = HLFiles.sessionFile,
              let data = try? HLFiles.encoder.encode(schedule) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func clear() {
        guard let url = HLFiles.sessionFile else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - The weather cache

enum ConditionsCache {
    static func url(for key: String) -> URL? {
        HLFiles.conditionsCacheDirectory()?.appendingPathComponent("\(key).json")
    }

    static func load(key: String) -> ConditionsBundle? {
        guard let url = url(for: key),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? HLFiles.decoder.decode(ConditionsBundle.self, from: data)
    }

    static func save(_ bundle: ConditionsBundle, key: String) {
        guard let url = url(for: key),
              let data = try? HLFiles.encoder.encode(bundle) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Most recent cached bundle across every location, used on a cold start
    /// before the device has a fix.
    static func mostRecent() -> ConditionsBundle? {
        guard let dir = HLFiles.conditionsCacheDirectory(),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path)
        else { return nil }
        return names
            .filter { $0.hasSuffix(".json") }
            .compactMap { name -> ConditionsBundle? in
                guard let data = try? Data(contentsOf: dir.appendingPathComponent(name))
                else { return nil }
                return try? HLFiles.decoder.decode(ConditionsBundle.self, from: data)
            }
            .max { $0.fetchedAt < $1.fetchedAt }
    }

    static func wipe() {
        guard let dir = HLFiles.conditionsCacheDirectory() else { return }
        try? FileManager.default.removeItem(at: dir)
    }
}
