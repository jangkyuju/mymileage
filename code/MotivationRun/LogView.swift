//
//  LogView.swift
//  MotivationRun
//

import SwiftUI

// MARK: - 월별 그룹

struct MonthGroup: Identifiable {
    let id: String           // "2025-02" (정렬용)
    let yearMonth: String    // "2025년 2월" (표시용)
    let sessions: [RunSession]  // 날짜 내림차순 정렬
}

// MARK: - 러닝 로그 뷰

struct LogView: View {
    let themeAccent: ThemeAccent
    let themeBackground: ThemeBackground
    let distanceUnit: DistanceUnit
    let appLanguage: AppLanguage
    var tabBarHeight: CGFloat = 0

    @State private var monthGroups: [MonthGroup] = []
    @State private var isLoading = false
    /// "yyyy-MM" of the month on screen; nil = current month
    @State private var monthKey: String? = nil
    @State private var showAddRun = false
    @Environment(\.scenePhase) private var scenePhase

    private func t(_ key: LK) -> String { L(key, appLanguage) }
    private var cAccent: Color  { themeBackground.isDark ? themeAccent.colorDark : themeAccent.color }
    private var cBg:     Color  { themeBackground.appBg }
    private var cCard:   Color  { themeBackground.cardBg }
    private var cText:   Color  { themeBackground.mainText }
    private var cSub:    Color  { themeBackground.subText }

    private static func key(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
    private var currentKey: String { monthKey ?? Self.key(for: Date()) }
    private var oldestKey: String { monthGroups.last?.id ?? Self.key(for: Date()) }
    private var sessions: [RunSession] { monthGroups.first { $0.id == currentKey }?.sessions ?? [] }

    private func monthDate(_ key: String) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        return Calendar.current.date(from: DateComponents(year: parts.first, month: parts.last, day: 1)) ?? Date()
    }
    private func shift(_ delta: Int) {
        guard let d = Calendar.current.date(byAdding: .month, value: delta, to: monthDate(currentKey)) else { return }
        monthKey = Self.key(for: d)
    }
    private var monthTitle: String {
        let f = DateFormatter(); f.locale = appLanguage.locale; f.dateFormat = t(.monthYearDateFormat)
        return f.string(from: monthDate(currentKey))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                cBg.ignoresSafeArea()
                ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        QuietPageHeader(title: "Log", guide: .log)
                            .padding(.bottom, 14.7)
                        monthLine
                            .guideAnchor(.logMonth)
                        monthOverview
                            .guideAnchor(.logOverview)
                            .padding(.top, 13)
                        HStack {
                            Text(t(.quietRunningLog)).font(AppFont.face(.semiBold, size: 15)).tracking(-0.3).foregroundStyle(cText)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button { showAddRun = true } label: {
                                LucideIcon("plus", size: 17)
                                    .foregroundStyle(cAccent)
                                    .frame(width: 30, height: 30)
                                    .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurface, in: Circle())
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, -7)
                            .padding(.trailing, -7)
                            .accessibilityLabel(t(.manualAddTitle))
                        }
                        .padding(.top, 22)
                        .padding(.bottom, 13)
                        if isLoading && monthGroups.isEmpty {
                            ProgressView().tint(cAccent).frame(maxWidth: .infinity).padding(.vertical, 30)
                        } else if sessions.isEmpty {
                            Text(t(.noRunsMsg))
                                .font(AppFont.callout())
                                .foregroundStyle(cSub)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 22)
                                .padding(.horizontal, 16)
                                .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
                        } else {
                            runList
                                .guideAnchor(.logList)
                            Text(footer)
                                .font(AppFont.caption())
                                .foregroundStyle(cSub)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 15)
                        }
                        Color.clear.frame(height: tabBarHeight + 8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                }
                .background(cBg)
                .guideScroll(scrollProxy, screen: .log)
                }
            }
            .guideHost(screen: .log, language: appLanguage)
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .preferredColorScheme(themeBackground.colorScheme)
            .onAppear { fetchSessions() }
            .onChange(of: appLanguage) { fetchSessions() }
            // 달리고 와서 앱을 다시 열면 새 기록이 보이게
            .onChange(of: scenePhase) { _, phase in if phase == .active { fetchSessions() } }
            .onReceive(NotificationCenter.default.publisher(for: SharedDataManager.manualRunsDidChange)) { _ in
                fetchSessions(force: true)
            }
            .sheet(isPresented: $showAddRun) {
                ManualRunEditor(existing: nil, distanceUnit: distanceUnit, language: appLanguage,
                                accentColor: cAccent,
                                otherRuns: monthGroups.flatMap(\.sessions),
                                initialDate: currentKey == Self.key(for: Date()) ? Date() : monthDate(currentKey)
                                    .addingTimeInterval(7 * 3600),
                                onSaved: { run in monthKey = Self.key(for: run.date) })
            }
        }
    }

    private var monthLine: some View {
        HStack {
            Text(monthTitle)
                .font(AppFont.scaled(.semiBold, size: 18, relativeTo: .headline))
                .tracking(-1.1)
                .foregroundStyle(cText)
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                Button { shift(-1) } label: {
                    LucideIcon("chevron-left", size: 16).frame(width: 16, height: 44).contentShape(Rectangle())
                }
                .disabled(currentKey <= oldestKey)
                .opacity(currentKey <= oldestKey ? 0.35 : 1)
                .accessibilityLabel(t(.sharePrevious))
                Button { shift(1) } label: {
                    LucideIcon("chevron-right", size: 16).frame(width: 16, height: 44).contentShape(Rectangle())
                }
                .disabled(currentKey >= Self.key(for: Date()))
                .opacity(currentKey >= Self.key(for: Date()) ? 0.35 : 1)
                .accessibilityLabel(t(.shareNext))
            }
            .foregroundStyle(cText)
            .buttonStyle(.plain)
        }
        .frame(height: 30)
    }

    private var runList: some View {
        VStack(spacing: 0) {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                NavigationLink {
                    RunSessionDetailView(
                        session: session,
                        runNumber: sessions.count - index,
                        distanceUnit: distanceUnit,
                        appLanguage: appLanguage,
                        themeAccent: themeAccent,
                        themeBackground: themeBackground
                    )
                } label: {
                    RunSessionCard(
                        session: session,
                        runNumber: sessions.count - index,
                        distanceUnit: distanceUnit,
                        language: appLanguage,
                        themeBackground: themeBackground,
                        cAccent: cAccent, cCard: cCard, cText: cText, cSub: cSub,
                        grouped: true
                    )
                }
                .buttonStyle(.plain)
                if index < sessions.count - 1 {
                    Rectangle().fill(themeBackground.lineColor).frame(height: 1)
                }
            }
        }
        .padding(.horizontal, 15)
        .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
    }

    private var footer: String {
        let minutes = Int(sessions.reduce(0) { $0 + $1.durationMinutes })
        let time = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
        return String(format: t(.quietLogFooterFmt), sessions.count, time, monthTitle)
    }

    private var monthOverview: some View {
        let distance = sessions.reduce(0) { $0 + $1.distanceKm } * distanceUnit.conversionFromKm
        return HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 9) {
                EyebrowLabel(text: t(.quietMonthlyDistance), color: cSub)
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(String(format: "%.1f", distance)).font(AppFont.number(size: 68)).fixedSize(horizontal: false, vertical: true).tracking(-1.6)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(distanceUnit.symbol).font(AppFont.scaled(.medium, size: 15, relativeTo: .callout)).foregroundStyle(cSub)
                }
                .foregroundStyle(cText)
                .frame(height: 64, alignment: .bottomLeading)
                // Barlow의 줄 높이가 64pt 틀보다 커서 위로 넘친다 — 목업 글자 위치에 맞춰 내린다
                .offset(y: 9.4)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                Text("\(sessions.count)").font(AppFont.scaled(.medium, size: 24, relativeTo: .title)).foregroundStyle(cText)
                Text(t(.quietActivitiesNoun)).font(AppFont.callout()).foregroundStyle(cSub)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.bottom, 4)
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 20)
        .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurface,
                    in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
    }

    private func fetchSessions(force: Bool = false) {
        guard force || !isLoading else { return }
        isLoading = true
        HealthKitService.shared.fetchAllRunningSessions { sessions in
            monthGroups = groupByMonth(sessions: sessions)
            isLoading = false
        }
    }

    private func groupByMonth(sessions: [RunSession]) -> [MonthGroup] {
        let fmt: DateFormatter = {
            let f = DateFormatter()
            f.locale = appLanguage.locale
            f.dateFormat = t(.monthYearDateFormat)
            return f
        }()
        var dict: [String: [RunSession]] = [:]
        for session in sessions { dict[Self.key(for: session.date), default: []].append(session) }
        return dict.keys.sorted(by: >).map { key in
            let groupSessions = (dict[key] ?? []).sorted { $0.date > $1.date }
            return MonthGroup(id: key, yearMonth: fmt.string(from: groupSessions.first?.date ?? Date()), sessions: groupSessions)
        }
    }
}

// MARK: - 러닝 세션 카드 (2행 레이아웃)

struct RunSessionCard: View {
    let session: RunSession
    let runNumber: Int
    let distanceUnit: DistanceUnit
    let language: AppLanguage
    let themeBackground: ThemeBackground
    let cAccent: Color
    let cCard: Color
    let cText: Color
    let cSub: Color

    private var distance: Double { session.distanceKm * distanceUnit.conversionFromKm }

    private var distanceStr: String { String(format: "%.2f", distance) }

    private var durationStr: String {
        let total = Int(session.durationMinutes)
        let h = total / 60
        let m = total % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    private var caloriesStr: String {
        session.calories > 0 ? String(format: "%.0f", session.calories) : "-"
    }

    private var paceStr: String {
        guard distance > 0 else { return "-" }
        let totalSec = Int(session.durationMinutes / distance * 60)
        return "\(totalSec / 60)′\(String(format: "%02d", totalSec % 60))″"
    }

    private var dateTimeStr: String {
        let f = DateFormatter()
        f.locale = language.locale
        f.setLocalizedDateFormatFromTemplate("EEEMMMd")
        let day = f.string(from: session.date)
        f.setLocalizedDateFormatFromTemplate("jmm")
        return "\(day) · \(f.string(from: session.date))"
    }

    var grouped: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(session.isManual ? "\(dateTimeStr) · \(L(.manualBadge, language))" : dateTimeStr)
                Spacer()
                Text(String(format: L(.quietRunFmt, language), runNumber))
            }
            .font(AppFont.caption())
            .foregroundStyle(cSub)
            .padding(.bottom, 9.7)
            HStack(alignment: .center, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(String(format: "%.2f", distance))
                        .font(AppFont.number(size: 36, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-0.5)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(distanceUnit.symbol).font(AppFont.callout()).foregroundStyle(cSub)
                }
                Spacer()
                LucideIcon("chevron-right", size: 16).foregroundStyle(cSub)
            }
            .foregroundStyle(cText)
            .frame(height: 36, alignment: .center)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { metadata }
                VStack(alignment: .leading, spacing: 5) { metadata }
            }
            .font(AppFont.callout())
            .foregroundStyle(cSub)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 15)
        .padding(.bottom, 16.3)
        .padding(.horizontal, grouped ? 0 : 15)
        .background(grouped ? Color.clear : cCard, in: RoundedRectangle(cornerRadius: grouped ? 0 : QuietStyle.cardRadius))
        .contentShape(Rectangle())
    }

    @ViewBuilder private var metadata: some View {
        HStack(spacing: 5) {
            LucideIcon("clock-3", size: 14)
            Text(durationStr)
        }
        Text("\(paceStr) /\(distanceUnit.symbol)")
        if let hr = session.avgHeartRateBpm, hr > 0 {
            Text("\(Int(hr.rounded())) bpm")
        }
    }
}


// MARK: - 수기 러닝 입력 (기록 탭 + 버튼 / 상세 화면 수정)

struct ManualRunEditor: View {
    @Environment(\.dismiss) private var dismiss
    let existing: RunSession?
    let distanceUnit: DistanceUnit
    let language: AppLanguage
    let accentColor: Color
    /// 중복 경고용 — 이미 있는 기록들
    var otherRuns: [RunSession] = []
    var onSaved: (RunSession) -> Void = { _ in }
    var onDeleted: () -> Void = {}

    @State private var date: Date
    @State private var distanceText: String
    @State private var hours: String
    @State private var minutes: String
    @State private var seconds: String
    @State private var caloriesText: String
    @State private var heartRateText: String
    @State private var showInvalid = false
    @State private var confirmDelete = false

    init(existing: RunSession?, distanceUnit: DistanceUnit, language: AppLanguage, accentColor: Color,
         otherRuns: [RunSession] = [], initialDate: Date = Date(),
         onDeleted: @escaping () -> Void = {}, onSaved: @escaping (RunSession) -> Void = { _ in }) {
        self.existing = existing
        self.distanceUnit = distanceUnit
        self.language = language
        self.accentColor = accentColor
        self.otherRuns = otherRuns
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        let totalSec = Int(((existing?.durationMinutes ?? 0) * 60).rounded())
        func field(_ v: Double?, _ fmt: String) -> String { v.map { $0 > 0 ? String(format: fmt, $0) : "" } ?? "" }
        _date = State(initialValue: min(existing?.date ?? initialDate, Date()))
        _distanceText = State(initialValue: field(existing.map { $0.distanceKm * distanceUnit.conversionFromKm }, "%.2f"))
        _hours = State(initialValue: totalSec >= 3600 ? "\(totalSec / 3600)" : "")
        _minutes = State(initialValue: totalSec > 0 ? "\(totalSec % 3600 / 60)" : "")
        _seconds = State(initialValue: totalSec > 0 ? "\(totalSec % 60)" : "")
        _caloriesText = State(initialValue: field(existing?.calories, "%.0f"))
        _heartRateText = State(initialValue: field(existing?.avgHeartRateBpm, "%.0f"))
    }

    private func t(_ key: LK) -> String { L(key, language) }
    /// 붙여넣기로 "nan"·"inf"·아주 큰 수가 들어올 수 있다 — 유한한 0 이상만 받는다
    static func number(_ text: String) -> Double? {
        guard let v = Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)),
              v.isFinite, v >= 0 else { return nil }
        return v
    }
    static func whole(_ text: String) -> Int { Int(min(number(text) ?? 0, 100_000)) }
    /// 한 번의 러닝으로 받을 범위: 0.01~1000 (표시 단위), 1초~100시간
    static func isValid(distance: Double, durationSec: Int) -> Bool {
        distance >= 0.01 && distance <= 1000 && durationSec > 0 && durationSec <= 100 * 3600
    }
    private func number(_ text: String) -> Double? { Self.number(text) }
    private var distance: Double { number(distanceText) ?? 0 }
    private var durationSec: Int {
        Self.whole(hours) * 3600 + Self.whole(minutes) * 60 + Self.whole(seconds)
    }
    private var isValid: Bool { Self.isValid(distance: distance, durationSec: durationSec) }

    private var paceText: String {
        guard isValid else { return "–" }
        let s = Int((Double(durationSec) / distance).rounded())
        return "\(s / 60)′\(String(format: "%02d", s % 60))″ /\(distanceUnit.symbol)"
    }

    /// 같은 날, 비슷한 거리의 건강 기록이 있으면 경고만 한다 (저장은 막지 않음)
    private var looksDuplicate: Bool {
        guard distance > 0 else { return false }
        let km = distance / distanceUnit.conversionFromKm
        return otherRuns.contains {
            !$0.isManual && Calendar.current.isDate($0.date, inSameDayAs: date)
                && abs($0.distanceKm - km) <= max(0.3, km * 0.05)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(t(.manualDateTime), selection: $date, in: ...Date())
                    HStack {
                        Text(t(.manualDistance))
                        Spacer()
                        TextField("0.00", text: $distanceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 110)
                        Text(distanceUnit.symbol).foregroundColor(.secondary)
                    }
                    HStack(spacing: 6) {
                        Text(t(.manualDuration))
                        Spacer()
                        durationField($hours, "h")
                        durationField($minutes, "m")
                        durationField($seconds, "s")
                    }
                    HStack {
                        Text(t(.manualPace))
                        Spacer()
                        Text(paceText).foregroundColor(.secondary)
                    }
                } footer: {
                    if showInvalid && !isValid {
                        Text(t(.manualInvalid)).foregroundColor(.red)
                    } else if looksDuplicate {
                        Text(t(.manualDuplicateWarn)).foregroundColor(.orange)
                    }
                }
                Section {
                    optionalRow(t(.manualCalories), $caloriesText, unit: "kcal")
                    optionalRow(t(.manualHeartRate), $heartRateText, unit: "bpm")
                } footer: {
                    Text(t(.manualFooter))
                }
                if existing != nil {
                    Section {
                        Button(t(.manualDelete), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(existing == nil ? t(.manualAddTitle) : t(.manualEditTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(t(.cancelButton)) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(t(.saveButton)) { save() }.bold()
                }
            }
            .confirmationDialog(t(.manualDeleteConfirm), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(t(.manualDelete), role: .destructive) {
                    if let existing { SharedDataManager.shared.deleteManualRun(id: existing.id) }
                    onDeleted()
                    dismiss()
                }
            }
        }
        .tint(accentColor)
    }

    private func durationField(_ text: Binding<String>, _ unit: String) -> some View {
        HStack(spacing: 2) {
            TextField("0", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 34)
            Text(unit).foregroundColor(.secondary)
        }
    }

    private func optionalRow(_ title: String, _ text: Binding<String>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("–", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            Text(unit).foregroundColor(.secondary)
        }
    }

    private func save() {
        guard isValid else { showInvalid = true; return }
        let hr = number(heartRateText) ?? 0
        let kcal = min(number(caloriesText) ?? 0, 100_000)
        let run = RunSession(
            id: existing?.id ?? UUID(),
            hkWorkoutID: nil,
            date: date,
            distanceKm: distance / distanceUnit.conversionFromKm,
            calories: kcal,
            durationMinutes: Double(durationSec) / 60,
            avgHeartRateBpm: hr > 0 && hr <= 300 ? hr : nil,
            source: .manual
        )
        SharedDataManager.shared.saveManualRun(run)
        onSaved(run)
        dismiss()
    }
}
