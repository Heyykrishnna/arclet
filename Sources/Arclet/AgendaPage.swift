import SwiftUI

struct AgendaPage: View {
  let agenda: AgendaController
  let accent: Color
  private let calendar = Calendar.current

  var body: some View {
    HStack(spacing: 9) {
      Card(tint: accent, padding: 10) {
        VStack(alignment: .leading, spacing: 5) {
          HStack {
            GlyphButton(icon: "chevron.left", title: "Previous month", size: 21) { moveMonth(-1) }
            Spacer(minLength: 4)
            Text(agenda.date, format: .dateTime.month(.wide).year())
              .font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 4)
            GlyphButton(icon: "chevron.right", title: "Next month", size: 21) { moveMonth(1) }
          }
          month
        }
      }.frame(minWidth: 190, idealWidth: 230, maxWidth: 260)
      Card(padding: 12) {
        VStack(alignment: .leading, spacing: 7) {
          HStack {
            Text(agenda.date, format: .dateTime.weekday(.wide).day().month(.abbreviated))
              .font(.system(size: 13, weight: .semibold))
            Spacer()
            ActionButton(title: "Today") { agenda.select(Date()) }
          }
          if agenda.authorized { events } else { permission }
        }
      }
    }
  }

  private var month: some View {
    let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
    let first = calendar.dateInterval(of: .month, for: agenda.date)?.start ?? agenda.date
    let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
    let days = calendar.range(of: .day, in: .month, for: first)?.count ?? 0
    let symbols = calendar.veryShortStandaloneWeekdaySymbols
    return LazyVGrid(columns: columns, spacing: 2) {
      ForEach(0..<7, id: \.self) { index in
        Text(symbols[(index + calendar.firstWeekday - 1) % 7])
          .font(.system(size: 9, weight: .semibold)).foregroundStyle(Ink.secondary)
          .frame(height: 11)
          .accessibilityHidden(true)
      }
      ForEach(0..<leading + days, id: \.self) { index in
        if index < leading {
          Color.clear.frame(height: 18).accessibilityHidden(true)
        } else if let date = calendar.date(byAdding: .day, value: index - leading, to: first) {
          dayButton(date, number: index - leading + 1)
        }
      }
    }
  }

  private func dayButton(_ date: Date, number: Int) -> some View {
    let selected = calendar.isDate(date, inSameDayAs: agenda.date)
    let today = calendar.isDateInToday(date)
    return Button {
      agenda.select(date)
    } label: {
      Text("\(number)").font(
        .system(size: 11, weight: selected || today ? .semibold : .medium, design: .monospaced)
      )
      .frame(maxWidth: .infinity).frame(height: 18)
      .foregroundStyle(selected ? Color.black : today ? accent : Ink.text)
      .background(selected ? accent : .clear, in: RoundedRectangle(cornerRadius: 5))
    }
    .buttonStyle(SurfaceButton(radius: 5))
    .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

