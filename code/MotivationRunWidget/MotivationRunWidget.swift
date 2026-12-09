//
//  MotivationRunWidget.swift
//  MotivationRunWidget
//
//  홈 화면(small · medium · large)과 잠금 화면(circular · rectangular · inline) 위젯.
//  디자인 자체는 QuietWidgetViews.swift (앱과 공유)에 있다.
//

import WidgetKit
import SwiftUI

// MARK: - 타임라인 엔트리

struct SimpleEntry: TimelineEntry {
    let date: Date
    let stats: MonthlyStats?
    let themeAccent: ThemeAccent
    let themeBackground: ThemeBackground
    let distanceUnit: DistanceUnit
    let language: AppLanguage
    let bgImageData: Data?
    let bgIsDark: Bool
    let widgetDesign: WidgetDesign
    let smallDesign: SmallWidgetDesign
    let isPro: Bool
    let runFrequency: RunFrequency

    var data: QuietWidgetData {
        QuietWidgetData(stats: stats, date: date, distanceUnit: distanceUnit,
                        language: language, runFrequency: runFrequency)
    }

    var hasPhoto: Bool { isPro && bgImageData != nil }

    var palette: QuietWidgetPalette {
        QuietWidgetPalette(background: themeBackground, accent: themeAccent,
                           photo: hasPhoto, photoIsDark: bgIsDark)
    }
}

// MARK: - 위젯 배경 모디파이어

extension View {
    @ViewBuilder
    func widgetBackground(entry: SimpleEntry) -> some View {
        if entry.isPro,
           let data = entry.bgImageData,
           let uiImage = UIImage(data: data) {
            // 어두운 배경: 약간 더 어둡게 / 밝은 배경: 약간 더 밝게 (가독성)
            let overlay: Color = entry.bgIsDark
                ? Color.black.opacity(0.2)
                : Color.white.opacity(0.2)
            self.containerBackground(for: .widget) {
                ZStack {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                    overlay
                }
            }
        } else {
            self.containerBackground(entry.themeBackground.cardBg, for: .widget)
        }
    }
}

// MARK: - 타임라인 프로바이더

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(date: Date(), stats: nil,
                    themeAccent: .blue, themeBackground: .white,
                    distanceUnit: .km, language: .english,
                    bgImageData: nil, bgIsDark: false,
                    widgetDesign: .complete, smallDesign: .total, isPro: false,
                    runFrequency: .everyOther)
    }

    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> Void) {
        let entry = makeEntry()
        // 날짜가 바뀌면 '오늘'·남은 일수가 바뀌므로 자정에도 갱신
        let cal = Calendar.current
        let hourLater = cal.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
        let midnight = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: Date()) ?? hourLater)
        completion(Timeline(entries: [entry], policy: .after(min(hourLater, midnight))))
    }

    private func makeEntry() -> SimpleEntry {
        let mgr = SharedDataManager.shared
        let bgData: Data? = {
            guard mgr.hasWidgetBackgroundImage() else { return nil }
            return mgr.loadWidgetBackgroundImageData()
        }()
        let appearance = mgr.getWidgetAppearance()
        return SimpleEntry(
            date: Date(),
            stats: mgr.getMonthlyStats(),
            themeAccent: mgr.getThemeAccent(),
            themeBackground: appearance.background(mgr.getThemeBackground()),
            distanceUnit: mgr.getDistanceUnit(),
            language: mgr.getLanguage(),
            bgImageData: bgData,
            bgIsDark: appearance.photoIsDark(mgr.isWidgetBgDark()),
            widgetDesign: mgr.getWidgetDesign(),
            smallDesign: mgr.getSmallWidgetDesign(),
            isPro: mgr.getIsPro(),
            runFrequency: mgr.getRunFrequency()
        )
    }
}

// MARK: - 위젯 진입점 (WidgetBundle로 여러 위젯 등록)

@main
struct MotivationRunWidgetBundle: WidgetBundle {
    var body: some Widget {
        HomeScreenWidget()
        LockScreenWidget()
    }
}

// MARK: - 홈 화면 위젯

struct HomeScreenWidget: Widget {
    let kind: String = "MotivationRunWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MotivationRunWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("MyMileage")
        .description("Check your monthly running progress.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MotivationRunWidgetEntryView: View {
    var entry: SimpleEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        let d = entry.data
        let p = entry.palette
        Group {
            switch family {
            case .systemSmall:
                QuietSmallWidget(design: entry.smallDesign.effective(isPro: entry.isPro), d: d, p: p)
            case .systemLarge:
                if entry.isPro {
                    QuietLargeWidget(d: d, p: p)
                } else {
                    QuietLockedWidget(d: d, p: p)
                }
            default:
                QuietMediumWidget(design: entry.widgetDesign.effective(isPro: entry.isPro), d: d, p: p)
            }
        }
        .widgetBackground(entry: entry)
    }
}

// MARK: - 잠금화면 위젯

struct LockScreenWidget: Widget {
    let kind: String = "MotivationRunLockWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            LockScreenWidgetEntryView(entry: entry)
        }
        .configurationDisplayName(L(.lockWidgetName, SharedDataManager.shared.getLanguage()))
        .description(L(.lockWidgetDescription, SharedDataManager.shared.getLanguage()))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenWidgetEntryView: View {
    var entry: SimpleEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        Group {
            if entry.isPro {
                switch family {
                case .accessoryCircular:
                    QuietLockCircular(d: entry.data)
                case .accessoryRectangular:
                    QuietLockRectangular(d: entry.data)
                case .accessoryInline:
                    QuietLockInline(d: entry.data)
                default:
                    EmptyView()
                }
            } else {
                // Pro 미구매 시 잠금화면 위젯에 안내 표시
                switch family {
                case .accessoryCircular:
                    ZStack {
                        AccessoryWidgetBackground()
                        Image(systemName: "lock.fill")
                            .font(.system(size: 20))
                    }
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10))
                            Text("MyMileage Pro")
                                .font(.system(size: 12, weight: .bold))
                                .lineLimit(1)
                        }
                        Text(L(.lockWidgetProRequired, entry.language))
                            .font(.system(size: 11))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                    }
                case .accessoryInline:
                    Label("MyMileage Pro", systemImage: "lock.fill")
                default:
                    EmptyView()
                }
            }
        }
        .containerBackground(.clear, for: .widget)
    }
}
