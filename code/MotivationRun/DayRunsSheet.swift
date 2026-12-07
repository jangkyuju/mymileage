//
//  DayRunsSheet.swift
//  MotivationRun
//
//  대시보드 차트에서 날짜를 누르면 뜨는 시트 — 그날의 러닝을 모두 보여주고,
//  각 러닝을 누르면 상세(RunSessionDetailView)로 이동한다.
//

import SwiftUI

struct DayRunsSheet: View {
    let sessions: [RunSession]          // 그날 러닝, 시간순
    let allSessions: [RunSession]       // 월 내 러닝 번호 계산용
    let distanceUnit: DistanceUnit
    let appLanguage: AppLanguage
    let themeAccent: ThemeAccent
    let themeBackground: ThemeBackground

    private func t(_ key: LK) -> String { L(key, appLanguage) }
    private var cAccent: Color { themeBackground.isDark ? themeAccent.colorDark : themeAccent.color }
    private var cBg: Color { themeBackground.appBg }
    private var cCard: Color { themeBackground.cardBg }
    private var cText: Color { themeBackground.mainText }
    private var cSub: Color { themeBackground.subText }

    private var dateTitle: String {
        guard let date = sessions.first?.date else { return "" }
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.setLocalizedDateFormatFromTemplate("EEEEMMMMd")
        return f.string(from: date)
    }

    private var totalDistance: Double {
        sessions.reduce(0) { $0 + $1.distanceKm } * distanceUnit.conversionFromKm
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(dateTitle)
                            .font(AppFont.face(.bold, size: 20))
                            .foregroundColor(cText)
                        Text("\(sessions.count == 1 ? t(.dayRunsTitleOne) : String(format: t(.dayRunsTitleFmt), sessions.count)) · \(String(format: "%.2f", totalDistance)) \(distanceUnit.symbol)")
                            .font(AppFont.face(.medium, size: 13))
                            .foregroundColor(cSub)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 4)

                    ForEach(sessions) { session in
                        NavigationLink {
                            RunSessionDetailView(
                                session: session,
                                runNumber: runNumber(of: session),
                                distanceUnit: distanceUnit,
                                appLanguage: appLanguage,
                                themeAccent: themeAccent,
                                themeBackground: themeBackground,
                                backLabel: "Dashboard"
                            )
                            .toolbar(.visible, for: .navigationBar)
                        } label: {
                            row(session)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(cBg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(themeBackground.colorScheme)
    }

    /// 그 달 안에서 몇 번째 러닝인지 (오래된 순 1부터)
    private func runNumber(of session: RunSession) -> Int {
        let cal = Calendar.current
        let month = allSessions
            .filter { cal.isDate($0.date, equalTo: session.date, toGranularity: .month) }
            .sorted { $0.date < $1.date }
        return (month.firstIndex { $0.id == session.id } ?? 0) + 1
    }

    private func row(_ s: RunSession) -> some View {
        RunSessionCard(session: s, runNumber: runNumber(of: s), distanceUnit: distanceUnit,
                       language: appLanguage, themeBackground: themeBackground,
                       cAccent: cAccent, cCard: cCard, cText: cText, cSub: cSub)
    }

    private func metric(_ icon: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(cAccent)
            Text(value)
                .font(AppFont.face(.semiBold, size: 12))
                .foregroundColor(cText)
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        let h = total / 60, m = total % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    private func pace(_ s: RunSession, dist: Double) -> String {
        guard dist > 0 else { return "-" }
        let sec = Int((s.durationMinutes / dist * 60).rounded())
        return "\(sec / 60)'\(String(format: "%02d", sec % 60))\" /\(distanceUnit.symbol)"
    }
}
