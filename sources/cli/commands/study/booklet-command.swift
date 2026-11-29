import ArgumentParser
import FolioActions
import FolioDomain
import FolioStorage
import Foundation

struct BookletCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "booklet", abstract: String(localized: .bookletAbstract),
        subcommands: subcommandTypes)
}

extension CourseStore {
    // 다시 그린 그림을 PDF로 그린다. 액션은 WebKit 없이 빌드하므로, 명령이 여기서 그려 넘기지 않으면 문제지에서 자른 그림만 들어간다.
    func collectionArt() -> [UUID: ProblemCollectionFiles.Art] {
        var art: [UUID: ProblemCollectionFiles.Art] = [:]
        for (id, doc) in problemArt() {
            let a = ProblemCollectionFiles.Art(
                figure: doc.model.figure.flatMap(PageRender.figurePDF), solution: doc.model.solutionFigure.flatMap(PageRender.figurePDF))
            if a.figure != nil || a.solution != nil { art[id] = a }
        }
        return art
    }
}

extension [UUID: ProblemCollectionFiles.Art] {
    // 노트의 증명 안에 있던 그림(SVG)을 PDF로 그려 더한다. 그리지 못한 그림은 빠지고 그 자리는 그림 없이 찍힌다.
    mutating func add(proofFigures: [UUID: [String: String]]) {
        for (id, figures) in proofFigures {
            for (path, svg) in figures {
                guard let pdf = PageRender.figurePDF(svg) else { continue }
                self[id, default: ProblemCollectionFiles.Art()].proof[path] = pdf
            }
        }
    }
}
