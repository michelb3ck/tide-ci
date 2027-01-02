import SwiftUI
import TideCore













enum SentenceWords {


    static let fieldPlaceholder = "Satz eingeben"



    static let saveWord = "Satz sichern"


    static let undoWord = "Rückgängig"
    static let changeWord = "Ändern"



    static func classWord(_ sentenceClass: SentenceClass) -> String {
        switch sentenceClass {
        case .event: "Termin"
        case .task: "Aufgabe"
        case .pinnedTask: "feste Aufgabe"
        case .note: "Notiz"
        }
    }











    static func understood(for task: TideTask) -> String {
        "Verstanden als \(understoodWord(for: task)): \(task.title)"
    }





    static func understoodWord(for task: TideTask) -> String {
        if task.status == .inbox { return "noch unklar" }
        return task.pinnedStart != nil ? classWord(.pinnedTask) : classWord(.task)
    }







    static func inboxQuestion(for reading: SentenceReading) -> String {
        if let alternative = reading.alternative {
            return "Ist das \(classWord(reading.sentenceClass)) oder \(classWord(alternative))?"
        }
        switch reading.sentenceClass {
        case .event: return "Soll das ein Termin im Kalender werden oder eine Aufgabe?"
        case .note: return "Soll das eine Notiz werden oder eine Aufgabe?"
        case .task, .pinnedTask: return "Was soll damit passieren?"
        }
    }
}












struct SentenceBanner: View {

    let line: String


    let problem: String?
    let onUndo: () -> Void
    let onChange: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize







    #if os(iOS)

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isShortScreen: Bool { verticalSizeClass == .compact }
    #else
    private var isShortScreen: Bool { false }
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if typeSize.isAccessibilitySize {   




                VStack(alignment: .leading, spacing: 8) {
                    understoodLine
                    undoButton
                    changeButton
                }
            } else if typeSize >= .xxLarge {





                VStack(alignment: .leading, spacing: 8) {
                    understoodLine
                    HStack(spacing: 16) { undoButton; changeButton }
                }
            } else {
                HStack(spacing: 16) {
                    understoodLine
                    Spacer(minLength: 8)
                    undoButton
                    changeButton
                }
            }
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial)
    }




















    private var understoodLine: some View {
        Text(line)
            .font(.subheadline)
            .lineLimit(typeSize.isAccessibilitySize && isShortScreen ? 2 : 4)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("add.banner")
    }




    private var undoButton: some View {
        Button(SentenceWords.undoWord, action: onUndo)
            .fixedSize()
            .accessibilityIdentifier("add.banner.undo")
    }

    private var changeButton: some View {
        Button(SentenceWords.changeWord, action: onChange)
            .fixedSize()
            .accessibilityIdentifier("add.banner.change")
    }
}
