import Foundation
import StepMossaicDomain

@testable import StepMossaicGlance

/// A Gregorian calendar in a fixed time zone.
func makeCalendar(_ timeZone: String = "UTC") -> Calendar {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: timeZone)!
  return calendar
}

func makeDate(
  _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0,
  calendar: Calendar = makeCalendar()
) -> Date {
  calendar.date(
    from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

func makeDay(
  _ year: Int, _ month: Int, _ day: Int, calendar: Calendar = makeCalendar()
) -> Day {
  Day(containing: makeDate(year, month, day, calendar: calendar), calendar: calendar)
}

func makeParameters(
  sizeUnit: Double = 0.5, colorLevel: Double = 2, bumpiness: Double = 0.3, seed: UInt64 = 202612,
  totalSteps: Int = 1_000
) -> MarimoParameters {
  MarimoParameters(
    sizeUnit: sizeUnit, colorLevel: colorLevel, bumpiness: bumpiness, seed: seed,
    totalSteps: totalSteps)
}

/// Content captured on `date`, with three recent days: no data, 0 steps, level 3.
func makeContent(
  at date: Date, marimoImage: MarimoImageName? = nil, calendar: Calendar = makeCalendar()
) -> GlanceContent {
  let day = Day(containing: date, calendar: calendar)
  return GlanceContent(
    updatedAt: date,
    day: day,
    todaySteps: 3_412,
    marimoImage: marimoImage,
    recentDays: [
      GlanceDay(day: day.adding(days: -2, calendar: calendar), level: nil),
      GlanceDay(day: day.adding(days: -1, calendar: calendar), level: .empty),
      GlanceDay(day: day, level: StepLevel(rawValue: 3)),
    ],
    levelScale: StepLevelScale(positiveLevelCount: 4)
  )
}

/// Runs `body` with a not-yet-created directory and removes it afterwards.
func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
  let directory = FileManager.default.temporaryDirectory
    .appending(path: "GlanceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
  defer { try? FileManager.default.removeItem(at: directory) }
  try body(directory)
}
