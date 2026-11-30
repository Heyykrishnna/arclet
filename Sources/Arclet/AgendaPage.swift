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

