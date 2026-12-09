//
//  RunSessionDetailView.swift
//  MotivationRun
//

import SwiftUI

private let detailDateFormatter: DateFormatter = {
    let f = DateFormatter()
    return f
}()

struct RunSessionDetailView: View {
    let session: RunSession
    let runNumber: Int
    let distanceUnit: DistanceUnit
    let appLanguage: AppLanguage
    let themeAccent: ThemeAccent
    let themeBackground: ThemeBackground
    /// Back-link label — the screen this detail was opened from (defaults to the running log)
    var backLabel: String? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openShareForRun) private var openShareForRun
    @State private var showEditor = false
    @State private var difficulty: Double = 0.5
    @State private var diary: String = ""
    /// 마지막으로 읽거나 저장한 값 — 바뀌지 않았으면 다시 쓰지 않는다
    @State private var savedDifficulty: Double = 0.5
    @State private var savedDiary: String = ""
    /// 수기 기록을 지운 뒤에는 화면이 닫히면서 메모를 다시 만들면 안 된다
    @State private var runDeleted = false
    @FocusState private var isDiaryFocused: Bool

    private func t(_ key: LK) -> String { L(key, appLanguage) }
    private var cAccent: Color { themeBackground.isDark ? themeAccent.colorDark : themeAccent.color }
    private var cBg: Color { themeBackground.appBg }
    private var cCard: Color { themeBackground.cardBg }
    private var cText: Color { themeBackground.mainText }
    private var cSub: Color { themeBackground.subText }

    // MARK: - Stat Formatters

    private var durationStr: String {
        let total = Int(session.durationMinutes)
        let h = total / 60
        let m = total % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    private var distanceStr: String {
        String(format: "%.2f", session.distanceKm * distanceUnit.conversionFromKm)
    }

    private var paceStr: String {
        let dist = session.distanceKm * distanceUnit.conversionFromKm
        guard dist > 0 else { return "-" }
        let totalSec = Int((session.durationMinutes / dist) * 60)
        return "\(totalSec / 60)′\(String(format: "%02d", totalSec % 60))″"
    }

    private var caloriesStr: String {
        session.calories > 0 ? session.calories.formatted(.number.precision(.fractionLength(0)).locale(appLanguage.locale)) : "-"
    }

    private var dateStr: String {
        detailDateFormatter.locale = appLanguage.locale
        detailDateFormatter.setLocalizedDateFormatFromTemplate("EEEdMMMM")
        return detailDateFormatter.string(from: session.date)
    }

    private func difficultyLabel(_ v: Double) -> String {
        switch v {
        case ..<0.2: return t(.difficultyVeryEasy)
        case ..<0.4: return t(.difficultyEasy)
        case ..<0.6: return t(.difficultyModerate)
        case ..<0.8: return t(.difficultyHard)
        default:     return t(.difficultyVeryHard)
        }
    }

    // MARK: - Body

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                QuietPageHeader()
                    .padding(.bottom, 17)
                HStack {
                    Button { dismiss() } label: {
                        HStack(spacing: 6) {
                            LucideIcon("chevron-left")
                            Text(backLabel ?? t(.quietRunningLog)).font(AppFont.callout())
                        }
                        .foregroundStyle(cSub)
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                    }
                    Spacer()
                    if session.isManual {
                        Button { saveJournal(); showEditor = true } label: {
                            Text(t(.manualEdit)).font(AppFont.face(.medium, size: 13))
                                .foregroundStyle(cAccent)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurfaceOnPaper, in: Capsule())
                        }
                    }
                    if openShareForRun != nil {
                        Button { shareRun() } label: {
                            LucideIcon("share-2")
                                .foregroundStyle(cAccent).frame(width: 36, height: 36)
                                .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurfaceOnPaper, in: Circle())
                        }
                        .accessibilityLabel(t(.shareThisRunA11y))
                    }
                }
                .buttonStyle(.plain)
                .padding(.bottom, 22)
                dateHeader
                distanceHero
                    .padding(.top, 19)
                    .padding(.bottom, 13)
                statsCard
                sectionHead(t(.quietHowItFelt))
                difficultyCard
                sectionHead(t(.quietRunNotes))
                notesCard
                if openShareForRun != nil {
                    Button { shareRun() } label: {
                        HStack(spacing: 7) {
                            LucideIcon("share-2", size: 16)
                            Text(t(.shareThisRunA11y)).font(AppFont.face(.medium, size: 13))
                        }
                        .foregroundStyle(cAccent)
                        .frame(maxWidth: .infinity)
                        .padding(11)
                        .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurfaceOnPaper,
                                    in: RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 19)
                }
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .background(cBg.ignoresSafeArea())
        .navigationTitle(t(.detailNavTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(themeBackground.colorScheme)
        .onAppear { loadJournal() }
        .sheet(isPresented: $showEditor) {
            // 저장·삭제 후에는 목록으로 돌아가 새 값을 보여 준다
            ManualRunEditor(existing: session, distanceUnit: distanceUnit, language: appLanguage,
                            accentColor: cAccent, onDeleted: { runDeleted = true; dismiss() }) { _ in dismiss() }
        }
        .onDisappear { saveJournal() }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(t(.doneButton)) {
                    isDiaryFocused = false
                }
                .font(AppFont.face(.semiBold, size: 15))
                .foregroundColor(cAccent)
            }
        }
    }

    private func shareRun() {
        saveJournal()
        openShareForRun?(session)
    }

    private func sectionHead(_ title: String) -> some View {
        Text(title)
            .font(AppFont.face(.semiBold, size: 15))
            .tracking(-0.3)
            .foregroundColor(cText)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 22)
            .padding(.bottom, 12)
    }

    private var monthName: String {
        detailDateFormatter.locale = appLanguage.locale
        detailDateFormatter.setLocalizedDateFormatFromTemplate("LLLL")
        return detailDateFormatter.string(from: session.date)
    }

    // MARK: - Date Header

    private var dateHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            EyebrowLabel(text: "\(String(format: t(.quietRunFmt), runNumber)) / \(monthName)", color: cSub, size: 12)
                .padding(.bottom, 12)
            Text(dateStr)
                .font(AppFont.face(.semiBold, size: 26))
                .tracking(-1)
                .foregroundColor(cText)
            Text("\(session.date.formatted(date: .omitted, time: .shortened)) · \(t(.quietRunningActivity))")
                .font(AppFont.callout())
                .foregroundColor(cSub)
                .padding(.top, 5)
        }
    }

    // MARK: - Stats Card (2×2 grid)

    private var distanceHero: some View {
        VStack(alignment: .leading, spacing: 10) {
            EyebrowLabel(text: t(.dashboardTotalDistance), color: cSub)
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(distanceStr).font(AppFont.number(size: 90)).fixedSize(horizontal: false, vertical: true).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.6)
                Text(distanceUnit.symbol).font(AppFont.scaled(.medium, size: 15, relativeTo: .callout)).foregroundStyle(cSub)
            }
            .foregroundStyle(cText)
            .frame(height: 85, alignment: .bottomLeading)
            // 90pt Barlow 줄 높이가 85pt 틀보다 커서 위로 넘친다 — 목업 글자 위치로 내린다
            .offset(y: 11.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurface,
                    in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
    }

    private var statsCard: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
            statCell(value: durationStr, unit: "", label: t(.dashboardTotalDuration), icon: "clock-3")
            statCell(value: paceStr, unit: "/\(distanceUnit.symbol)", label: t(.dashboardAvgPace), icon: "gauge")
            statCell(value: caloriesStr, unit: "kcal", label: t(.dashboardTotalCalories), icon: "flame")
            statCell(value: session.avgHeartRateBpm.map { $0 > 0 ? String(Int($0.rounded())) : "–" } ?? "–",
                     unit: "bpm", label: t(.quietAvgHeartRate), icon: "heart")
        }
    }

    private func statCell(value: String, unit: String, label: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 12.3) {
            HStack(spacing: 6) {
                LucideIcon(icon, size: 14).foregroundStyle(cAccent)
                Text(label).font(AppFont.caption()).foregroundStyle(cSub).lineLimit(1).minimumScaleFactor(0.8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(AppFont.scaled(.medium, size: 23, relativeTo: .title)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.7)
                if !unit.isEmpty { Text(unit).font(AppFont.caption()).foregroundStyle(cSub) }
            }
            .foregroundStyle(cText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 15)
        .background(cCard, in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Difficulty Card

    private var difficultyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t(.quietEffortLevel)).font(AppFont.face(.medium, size: 13)).foregroundColor(cText)
                Spacer()
                if session.journalID != nil {
                    Text(difficultyLabel(difficulty)).font(AppFont.callout()).foregroundColor(cAccent)
                }
            }
            .padding(.bottom, 14)
            if session.journalID != nil {
                QuietSlider(value: $difficulty, accent: cAccent, track: themeBackground.lineColor,
                            label: t(.quietEffortLevel), valueText: difficultyLabel(difficulty))
                HStack {
                    Text(t(.difficultyVeryEasy))
                    Spacer()
                    Text(t(.difficultyVeryHard))
                }
                .font(AppFont.caption())
                .foregroundColor(cSub)
                .padding(.top, 13.1)
            } else {
                Text(t(.journalUnavailable)).font(AppFont.callout()).foregroundColor(cSub)
            }
        }
        .padding(15)
        .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
    }

    // MARK: - Notes Card

    private var notesCard: some View {
        Group {
            if session.journalID != nil {
                ZStack(alignment: .topLeading) {
                    if diary.isEmpty {
                        Text(t(.journalDiaryPlaceholder))
                            .foregroundColor(themeBackground.inkOff)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $diary)
                        .foregroundColor(cText)
                        .lineSpacing(6)
                        .frame(minHeight: 68)   // + 위아래 6 = 목업 상자 최소 80pt
                        .scrollContentBackground(.hidden)
                        .background(Color.clear)
                        .focused($isDiaryFocused)
                }
                .font(AppFont.body())
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
            } else {
                Text(t(.journalUnavailable))
                    .font(AppFont.body())
                    .foregroundColor(cSub)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 15)
            }
        }
        .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
    }

    // MARK: - Persistence

    private func loadJournal() {
        guard let wid = session.journalID,
              let entry = SharedDataManager.shared.loadJournalEntry(for: wid) else { return }
        difficulty = entry.difficulty
        diary = entry.diary
        savedDifficulty = entry.difficulty
        savedDiary = entry.diary
    }

    private func saveJournal() {
        guard !runDeleted, let wid = session.journalID,
              difficulty != savedDifficulty || diary != savedDiary else { return }
        savedDifficulty = difficulty
        savedDiary = diary
        SharedDataManager.shared.saveJournalEntry(
            RunJournalEntry(difficulty: difficulty, diary: diary, updatedAt: Date()),
            for: wid
        )
    }
}


/// Range input styled like the mockup: thin rounded track, accent fill, small accent knob.
struct QuietSlider: View {
    @Binding var value: Double
    let accent: Color
    let track: Color
    let label: String
    let valueText: String

    var body: some View {
        GeometryReader { geo in
            let knob: CGFloat = 16
            let w = max(geo.size.width - knob, 1)
            let x = CGFloat(min(max(value, 0), 1)) * w
            ZStack(alignment: .leading) {
                Capsule().fill(track).frame(height: 6)
                    .overlay(Capsule().stroke(track.opacity(0.6), lineWidth: 0.5))
                Capsule().fill(accent).frame(width: x + knob / 2, height: 6)
                Circle().fill(accent).frame(width: knob, height: knob).offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                value = Double(min(max((g.location.x - knob / 2) / w, 0), 1))
            })
        }
        .frame(height: 25)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(value + 0.1, 1)
            case .decrement: value = max(value - 0.1, 0)
            @unknown default: break
            }
        }
    }
}
