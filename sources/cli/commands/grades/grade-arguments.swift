import ArgumentParser
import FolioActions
import FolioDomain
import Foundation

extension Aggregation: ExpressibleByArgument {
    public init?(argument: String) {
        guard let v = try? JSONDecoder().decode(Aggregation.self, from: Data("\"\(argument)\"".utf8)) else { return nil }
        self = v
    }
    public static var allValueStrings: [String] { ["sum", "mean", "single", "dropLowest:<n>", "bestOf:<n>"] }
}

func bar(_ fraction: Double, width: Int = 10) -> String {
    let filled = Int((min(max(fraction, 0), 1) * Double(width)).rounded())
    return String(repeating: "█", count: filled) + String(repeating: "░", count: width - filled)
}
