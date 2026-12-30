import Foundation
import ImpulseGateCore

public struct SharedSnapshot: Codable, Sendable, Equatable {
    public var config: AppRuleConfig
    public var pendingRuleChange: PendingRuleChange?
    public var activePass: ActivePass?
    public var activeHold: ActiveHold?
    public var focusSession: FocusSessionState?
    public var pendingCheckInRequestedAt: Date?
    public var dailyLimitReachedDate: Date?
    public var history: [CheckInHistoryEntry]
    public var selectionData: Data?
    public var focusSelectionData: Data?

    public init(
        config: AppRuleConfig = AppRuleConfig(),
        pendingRuleChange: PendingRuleChange? = nil,
        activePass: ActivePass? = nil,
        activeHold: ActiveHold? = nil,
        focusSession: FocusSessionState? = nil,
        pendingCheckInRequestedAt: Date? = nil,
        dailyLimitReachedDate: Date? = nil,
        history: [CheckInHistoryEntry] = [],
        selectionData: Data? = nil,
        focusSelectionData: Data? = nil
    ) {
        self.config = config
        self.pendingRuleChange = pendingRuleChange
        self.activePass = activePass
        self.activeHold = activeHold
        self.focusSession = focusSession
        self.pendingCheckInRequestedAt = pendingCheckInRequestedAt
        self.dailyLimitReachedDate = dailyLimitReachedDate
        self.history = history
        self.selectionData = selectionData
        self.focusSelectionData = focusSelectionData
    }
}

public final class SharedStateStore: Sendable {
    private let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else if let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ImpulseGateSharedConstants.appGroupIdentifier
        ) {
            self.fileURL = containerURL.appendingPathComponent("impulsegate-state.json")
        } else {
            let fallbackDir =
                FileManager.default.urls(
                    for: .applicationSupportDirectory,
                    in: .userDomainMask
                ).first ?? FileManager.default.temporaryDirectory
            self.fileURL = fallbackDir.appendingPathComponent("impulsegate-state.json")
        }
    }

    public func load() -> SharedSnapshot {
        guard let data = try? Data(contentsOf: fileURL) else {
            return SharedSnapshot()
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(SharedSnapshot.self, from: data)) ?? SharedSnapshot()
    }

    public func save(_ snapshot: SharedSnapshot) {
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else {
            return
        }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
