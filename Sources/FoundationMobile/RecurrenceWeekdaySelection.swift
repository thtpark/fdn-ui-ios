import FoundationCore

struct RecurrenceWeekday: Identifiable, Equatable, Sendable {
  let id: Int
  let shortLabel: String
  let fullName: String

  static let emptySelectionMessage = "Select at least one weekday."

  static let all: [RecurrenceWeekday] = [
    RecurrenceWeekday(id: 1, shortLabel: "Mon", fullName: "Monday"),
    RecurrenceWeekday(id: 2, shortLabel: "Tue", fullName: "Tuesday"),
    RecurrenceWeekday(id: 3, shortLabel: "Wed", fullName: "Wednesday"),
    RecurrenceWeekday(id: 4, shortLabel: "Thu", fullName: "Thursday"),
    RecurrenceWeekday(id: 5, shortLabel: "Fri", fullName: "Friday"),
    RecurrenceWeekday(id: 6, shortLabel: "Sat", fullName: "Saturday"),
    RecurrenceWeekday(id: 7, shortLabel: "Sun", fullName: "Sunday"),
  ]
}

extension EditorDraft {
  var normalizedRecurrenceWeekdays: [Int] {
    Array(Set(recurrenceWeekdays.filter { (1...7).contains($0) })).sorted()
  }

  func isRecurrenceWeekdaySelected(_ day: Int) -> Bool {
    normalizedRecurrenceWeekdays.contains(day)
  }

  mutating func setRecurrenceWeekday(_ day: Int, isSelected: Bool) {
    guard (1...7).contains(day) else { return }
    var selected = Set(normalizedRecurrenceWeekdays)
    if isSelected {
      selected.insert(day)
    } else {
      selected.remove(day)
    }
    recurrenceWeekdays = selected.sorted()
  }

  mutating func toggleRecurrenceWeekday(_ day: Int) {
    setRecurrenceWeekday(day, isSelected: !isRecurrenceWeekdaySelected(day))
  }

  func requiresWeeklyWeekdaySelection(for kind: EditorKind) -> Bool {
    switch kind {
    case .taskRecurrence:
      recurrenceCadence == "weekly"
    case .taskCreate:
      repetitive && configureRecurrence && recurrenceCadence == "weekly"
    default:
      false
    }
  }

  func recurrenceWeekdayValidationMessage(for kind: EditorKind) -> String? {
    guard requiresWeeklyWeekdaySelection(for: kind), normalizedRecurrenceWeekdays.isEmpty else {
      return nil
    }
    return RecurrenceWeekday.emptySelectionMessage
  }

  var recurrenceWeekdaySummary: String {
    let selected = RecurrenceWeekday.all.filter { isRecurrenceWeekdaySelected($0.id) }
    return selected.isEmpty
      ? "None selected"
      : selected.map(\.shortLabel).joined(separator: ", ")
  }
}
