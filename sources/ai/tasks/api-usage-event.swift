import FolioCore
import FolioDomain
import Foundation

public struct APIUsageEvent: LogEvent, Equatable {
    public static let type = "api_usage"
    public var task: ClaudeTask
    public var model: String
    public var usage: Usage

    public init(task: ClaudeTask, model: String, usage: Usage) {
        self.task = task
        self.model = model
        self.usage = usage
    }
}
