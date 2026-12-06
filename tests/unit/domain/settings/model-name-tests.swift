import FolioCore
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

    @Test func theChosenModelsAreListedOnceFromTheDefault() {
        var settings = Settings()
        // 앱은 모델을 적어 두지 않으므로, 고르기 전에는 아무 작업도 모델이 없다.
        #expect(settings.modelChoices.isEmpty && ClaudeTask.allCases.allSatisfy { settings.modelID(for: $0) == nil })
        settings.defaultModel = "model-a"
        settings.models[ClaudeTask.sameAnswer.rawValue] = TaskModel(model: "model-b", effort: .low)
        settings.models[ClaudeTask.grading.rawValue] = TaskModel(model: "model-a", effort: .high)
        #expect(settings.modelChoices == ["model-a", "model-b"])
        #expect(settings.modelID(for: .chat) == "model-a" && settings.modelID(for: .sameAnswer) == "model-b")
    }

    @Test func aFileWithoutATaskGetsItsDefault() throws {
        let data = Data(
            #"{"defaultModel": "model-a", "models": {"chat": {"model": "model-b", "effort": "low"}, "exam_plan": {"effort": "max"}, "future": {"model": "x", "effort": "low"}}}"#
                .utf8)
        let settings = try JSONDecoder().decode(Settings.self, from: data)
        #expect(settings.model(for: .chat) == TaskModel(model: "model-b", effort: .low))
        #expect(settings.model(for: .grading) == TaskModel.defaults(for: .grading) && settings.modelID(for: .grading) == "model-a")
        #expect(settings.models["future"] != nil)
        // 다시 쓴 파일에서 모델을 고르지 않은 작업은 effort만 가진다.
        let written = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(settings))
        #expect(written["models"]?["grading"] == .object(["effort": .string("high")]) && written["defaultModel"] == .string("model-a"))
    }
}
