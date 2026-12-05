import Foundation
import Testing

@testable import FolioDomain

struct ModelNameTests {
    @Test func idsReadAsFamilyAndVersion() {
        #expect(ModelName.display("claude-opus-5-5") == "Opus 5.5")
        #expect(ModelName.display("claude-haiku-4-5-20251001") == "Haiku 4.5")
        #expect(ModelName.display("claude-sonnet-5") == "Sonnet 5")
        #expect(ModelName.display("gpt-x") == "gpt-x")
        #expect(ModelName.display("opus") == "opus")
        #expect(ModelName.display("anthropic/claude-opus-5-5") == "Opus 5.5")
    }

    @Test func theFamilyPicksTheLogo() {
        #expect(ModelName.family("claude-haiku-5-5") == "claude")
        #expect(ModelName.family("anthropic/claude-opus-5-5") == "claude")
        #expect(ModelName.family("openai/gpt-6") == "openai")
    }

    @Test func theMenuListsEachModelOnceInTaskOrder() {
        var settings = Settings()
        #expect(settings.modelChoices == ["claude-opus-5-5", "claude-haiku-5-5"])
        settings.models[ClaudeTask.sameAnswer.rawValue] = TaskModel(model: "claude-sonnet-5-5", effort: .low)
        #expect(settings.modelChoices == ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"])
        for task in ClaudeTask.allCases { settings.models[task.rawValue] = TaskModel(model: "claude-opus-5-5", effort: .low) }
        #expect(settings.modelChoices == ["claude-opus-5-5", "claude-haiku-5-5"])
    }

    @Test func aFileWithoutATaskGetsItsDefault() throws {
        let data = Data(
            #"{"models": {"chat": {"model": "claude-haiku-5-5", "effort": "low"}, "future": {"model": "x", "effort": "low"}}}"#.utf8)
        let settings = try JSONDecoder().decode(Settings.self, from: data)
        #expect(settings.model(for: .chat) == TaskModel(model: "claude-haiku-5-5", effort: .low))
        #expect(settings.model(for: .grading) == TaskModel.defaults(for: .grading))
        #expect(settings.models["future"] != nil)
    }
}
