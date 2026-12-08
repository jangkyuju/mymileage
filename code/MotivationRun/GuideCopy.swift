import Foundation

/// 화면 안내 문구 (6개 언어). 순서는 `GuideStep.steps(_:)` 와 같다.
enum GuideCopy {
    struct UI { let skip, back, next, done, close, help: String }

    static func ui(_ lang: AppLanguage) -> UI {
        switch lang {
        case .korean:  return UI(skip: "건너뛰기", back: "이전", next: "다음", done: "완료", close: "안내 닫기", help: "이 화면 안내 보기")
        case .german:  return UI(skip: "Überspringen", back: "Zurück", next: "Weiter", done: "Fertig", close: "Anleitung schließen", help: "Anleitung für diesen Bildschirm")
        case .french:  return UI(skip: "Passer", back: "Retour", next: "Suivant", done: "Terminé", close: "Fermer le guide", help: "Guide de cet écran")
        case .chinese: return UI(skip: "跳过", back: "上一步", next: "下一步", done: "完成", close: "关闭指南", help: "查看本页指南")
        case .spanish: return UI(skip: "Omitir", back: "Atrás", next: "Siguiente", done: "Listo", close: "Cerrar guía", help: "Guía de esta pantalla")
        case .english: return UI(skip: "Skip", back: "Back", next: "Next", done: "Done", close: "Close guide", help: "Guide for this screen")
        }
    }

    static func step(_ screen: GuideScreen, _ index: Int, _ lang: AppLanguage) -> (title: String, body: String) {
        let list = steps(screen, lang)
        return list.indices.contains(index) ? list[index] : ("", "")
    }

    private typealias S = [(title: String, body: String)]

    private static func steps(_ screen: GuideScreen, _ lang: AppLanguage) -> S {
        switch lang {
        case .korean:  return ko(screen)
        case .german:  return de(screen)
        case .french:  return fr(screen)
        case .chinese: return zh(screen)
        case .spanish: return es(screen)
        case .english: return en(screen)
        }
    }

    // MARK: 한국어

    private static func ko(_ s: GuideScreen) -> S {
        let help = ("언제든 다시 보기", "이 버튼을 누르면 지금 화면의 안내를 다시 볼 수 있어요. 탭마다 안내가 따로 있어요.")
        switch s {
        case .dashboard: return [
            ("월 이동", "화살표로 지난 달 기록을 볼 수 있어요. 처음엔 이번 달이 보여요."),
            ("이번 달 목표", "목표까지 얼마나 왔는지 숫자와 링으로 보여줘요. 목표는 Settings › 월 목표에서 바꿔요."),
            ("일별 기록", "막대를 누르면 그날 달린 기록이 열려요. 위 탭은 거리·시간·칼로리, 오른쪽 버튼은 누적 그래프예요."),
            ("이번 달 요약", "선택한 달의 거리, 시간, 칼로리 합계예요."),
            ("당겨서 동기화", "화면을 아래로 당기면 Apple 건강의 새 기록을 바로 가져와요."),
            help]
        case .log: return [
            ("월 이동", "화살표로 다른 달의 기록 목록을 볼 수 있어요."),
            ("한 달 요약", "선택한 달의 총 거리와 러닝 횟수예요."),
            ("러닝 기록", "기록을 누르면 페이스, 시간 같은 상세 정보가 열려요. 상세 화면에서 바로 공유 카드도 만들 수 있어요."),
            help]
        case .calendar: return [
            ("월 이동", "화살표로 달을 바꿔요."),
            ("달린 날", "뛴 날은 색으로 칠해지고, 많이 뛸수록 진해져요. 날짜를 누르면 아래에 그날 기록이 보여요."),
            ("이번 달 요약", "선택한 달의 합계예요."),
            ("선택한 날", "고른 날짜의 러닝 기록이 여기에 나와요."),
            help]
        case .share: return [
            ("무엇을 공유할까", "한 번의 러닝부터 주·월·분기·1년까지, 공유할 기록 단위를 골라요."),
            ("기간 고르기", "화살표로 지난 러닝이나 지난 기간으로 옮겨요."),
            ("글자 색", "배경 사진에 맞춰 검정 또는 흰색 글자를 골라요."),
            ("레이아웃 고르기", "레이아웃을 누르면 배경 사진을 골라요. ✓를 누른 뒤 두 손가락으로 크기·회전, 드래그로 위치를 맞추고 저장하거나 공유해요. PRO 표시는 Pro 전용이에요."),
            help]
        case .settings: return [
            ("화면 스타일", "라이트·다크·시스템 모드와 포인트 색을 골라요. 위젯에도 같이 적용돼요."),
            ("월 목표", "거리·칼로리·시간 중 목표 종류를 고르고, 목표량과 일주일에 몇 번 뛸지 정해요."),
            ("단위와 언어", "거리 단위(km·mi)와 앱 언어를 바꿔요. 목표와 공유 카드도 바뀐 단위로 보여요."),
            ("매일 알림", "켜면 정한 시간에 러닝 알림이 와요. 켠 뒤 아래 줄에서 시간을 바꿔요."),
            ("Apple 건강 연결", "MyMileage는 Apple 건강에서 러닝 기록을 읽어요. 연결 전이면 눌러서 허용하고, 연결 후에는 눌러서 권한 관리 방법을 볼 수 있어요."),
            ("다른 앱 연동하기", "Garmin, Strava, Nike Run Club 같은 앱의 기록도 가져올 수 있어요. 그 앱 설정에서 Apple 건강 연결을 켜면 기록이 건강 앱을 거쳐 여기로 들어와요.\n예) Garmin Connect: 설정 › 연결된 앱 › Apple 건강\nStrava: 설정 › 애플리케이션, 서비스 및 기기 › 건강"),
            ("데이터 소스 고르기", "여러 앱이 같은 러닝을 기록하면 두 번 집계될 수 있어요. 여기서 기록을 가져올 앱만 골라요. 아무것도 고르지 않으면 모든 소스를 써요."),
            ("동기화", "마지막 동기화 시간이에요. 누르면 지금 바로 새 기록을 가져와요. 대시보드에서 아래로 당겨도 돼요."),
            ("위젯", "홈 화면 위젯 디자인을 크기별로 골라요. 위젯은 홈 화면을 길게 누르고 +에서 MyMileage를 찾아 추가해요."),
            help]
        }
    }

    // MARK: English

    private static func en(_ s: GuideScreen) -> S {
        let help = ("See this again", "Tap this button any time to replay the guide for the screen you’re on. Each tab has its own.")
        switch s {
        case .dashboard: return [
            ("Switch months", "Use the arrows to look back at earlier months. You start on this month."),
            ("This month’s goal", "The number and ring show how close you are. Change the goal in Settings › Monthly goal."),
            ("Daily runs", "Tap a bar to open that day’s runs. The tabs switch distance, time and calories; the right button shows a cumulative line."),
            ("Month summary", "Distance, time and calories for the month you picked."),
            ("Pull to sync", "Pull the screen down to fetch new runs from Apple Health right away."),
            help]
        case .log: return [
            ("Switch months", "Use the arrows to see another month’s runs."),
            ("Month at a glance", "Total distance and number of runs for the month you picked."),
            ("Your runs", "Tap a run for details like pace and time. You can make a share card right from the detail screen."),
            help]
        case .calendar: return [
            ("Switch months", "Use the arrows to change the month."),
            ("Run days", "Days you ran are shaded, darker for longer runs. Tap a date to see that day’s runs below."),
            ("Month summary", "Totals for the month you picked."),
            ("Selected day", "Runs from the date you picked show up here."),
            help]
        case .share: return [
            ("What to share", "Pick a unit: a single run, or a week, month, quarter or year."),
            ("Pick the period", "Use the arrows to move to earlier runs or periods."),
            ("Text color", "Choose black or white text to suit your background photo."),
            ("Pick a layout", "Tap a layout to choose a background photo. After ✓, pinch to resize and rotate, drag to move, then save or share. PRO layouts need Pro."),
            help]
        case .settings: return [
            ("Appearance", "Choose light, dark or system mode and an accent color. Your widgets follow it too."),
            ("Monthly goal", "Pick a goal type — distance, calories or time — then set the target and how many runs a week."),
            ("Units and language", "Switch between km and mi and change the app language. Goals and share cards follow the new unit."),
            ("Daily reminder", "Turn it on to get a run reminder at a set time. Change the time on the row below once it’s on."),
            ("Connect Apple Health", "MyMileage reads your runs from Apple Health. If it isn’t connected, tap to allow access; once connected, tap to see how to manage permissions."),
            ("Bring in other apps", "Runs from Garmin, Strava, Nike Run Club and similar apps work too. Turn on Apple Health in that app’s settings and runs flow through Health to here.\ne.g. Garmin Connect: Settings › Connected Apps › Apple Health\nStrava: Settings › Applications, Services, and Devices › Health"),
            ("Choose data sources", "If several apps record the same run, it can count twice. Pick only the apps you want runs from here. Pick none to use every source."),
            ("Sync", "When MyMileage last synced. Tap to fetch new runs now — or pull down on the Dashboard."),
            ("Widgets", "Choose a home screen widget design for each size. To add one, touch and hold the home screen, tap +, and find MyMileage."),
            help]
        }
    }

    // MARK: Deutsch

    private static func de(_ s: GuideScreen) -> S {
        let help = ("Jederzeit wieder ansehen", "Tippe auf diese Taste, um die Anleitung für diesen Bildschirm erneut zu sehen. Jeder Tab hat seine eigene.")
        switch s {
        case .dashboard: return [
            ("Monat wechseln", "Mit den Pfeilen siehst du frühere Monate. Du startest im aktuellen Monat."),
            ("Monatsziel", "Zahl und Ring zeigen, wie nah du deinem Ziel bist. Ändern kannst du es unter Einstellungen › Monatsziel."),
            ("Tägliche Läufe", "Tippe auf einen Balken, um die Läufe dieses Tages zu öffnen. Die Tabs wechseln Distanz, Zeit und Kalorien; die rechte Taste zeigt eine kumulierte Linie."),
            ("Monatsübersicht", "Distanz, Zeit und Kalorien für den gewählten Monat."),
            ("Zum Synchronisieren ziehen", "Zieh den Bildschirm nach unten, um neue Läufe sofort aus Apple Health zu holen."),
            help]
        case .log: return [
            ("Monat wechseln", "Mit den Pfeilen siehst du die Läufe eines anderen Monats."),
            ("Monat auf einen Blick", "Gesamtdistanz und Anzahl der Läufe im gewählten Monat."),
            ("Deine Läufe", "Tippe auf einen Lauf für Details wie Pace und Zeit. Dort kannst du auch direkt eine Teilen-Karte erstellen."),
            help]
        case .calendar: return [
            ("Monat wechseln", "Mit den Pfeilen wechselst du den Monat."),
            ("Lauftage", "Tage mit Läufen sind eingefärbt, dunkler bei längeren Läufen. Tippe auf ein Datum, um die Läufe unten zu sehen."),
            ("Monatsübersicht", "Summen für den gewählten Monat."),
            ("Gewählter Tag", "Hier erscheinen die Läufe des gewählten Datums."),
            help]
        case .share: return [
            ("Was teilen", "Wähle eine Einheit: einen einzelnen Lauf oder Woche, Monat, Quartal, Jahr."),
            ("Zeitraum wählen", "Mit den Pfeilen gehst du zu früheren Läufen oder Zeiträumen."),
            ("Textfarbe", "Wähle schwarzen oder weißen Text passend zu deinem Hintergrundfoto."),
            ("Layout wählen", "Tippe auf ein Layout, um ein Hintergrundfoto zu wählen. Nach ✓ mit zwei Fingern Größe und Drehung, per Ziehen die Position anpassen, dann sichern oder teilen. PRO-Layouts brauchen Pro."),
            help]
        case .settings: return [
            ("Darstellung", "Wähle hellen, dunklen oder System-Modus und eine Akzentfarbe. Deine Widgets übernehmen sie."),
            ("Monatsziel", "Wähle die Zielart – Distanz, Kalorien oder Zeit – und lege Ziel und Läufe pro Woche fest."),
            ("Einheit und Sprache", "Wechsle zwischen km und mi und ändere die App-Sprache. Ziele und Teilen-Karten folgen der neuen Einheit."),
            ("Tägliche Erinnerung", "Schalte sie ein, um zu einer festen Zeit erinnert zu werden. Die Uhrzeit änderst du danach in der Zeile darunter."),
            ("Apple Health verbinden", "MyMileage liest deine Läufe aus Apple Health. Ohne Verbindung tippen, um den Zugriff zu erlauben; danach tippen, um zu sehen, wie du Berechtigungen verwaltest."),
            ("Andere Apps einbinden", "Läufe aus Garmin, Strava, Nike Run Club und ähnlichen Apps funktionieren auch. Aktiviere Apple Health in den Einstellungen dieser App – die Läufe kommen dann über Health hierher.\nz. B. Garmin Connect: Einstellungen › Verbundene Apps › Apple Health\nStrava: Einstellungen › Anwendungen, Dienste und Geräte › Health"),
            ("Datenquellen wählen", "Zeichnen mehrere Apps denselben Lauf auf, kann er doppelt zählen. Wähle hier nur die Apps, deren Läufe zählen sollen. Ohne Auswahl werden alle Quellen genutzt."),
            ("Synchronisieren", "Zeitpunkt der letzten Synchronisierung. Tippe, um jetzt neue Läufe zu holen – oder zieh im Dashboard nach unten."),
            ("Widgets", "Wähle für jede Größe ein Widget-Design. Zum Hinzufügen den Home-Bildschirm gedrückt halten, auf + tippen und MyMileage suchen."),
            help]
        }
    }

    // MARK: Français

    private static func fr(_ s: GuideScreen) -> S {
        let help = ("Revoir à tout moment", "Touchez ce bouton pour revoir le guide de l’écran affiché. Chaque onglet a le sien.")
        switch s {
        case .dashboard: return [
            ("Changer de mois", "Les flèches affichent les mois précédents. Vous commencez sur le mois en cours."),
            ("Objectif du mois", "Le chiffre et l’anneau montrent où vous en êtes. Modifiez l’objectif dans Réglages › Objectif mensuel."),
            ("Courses du jour", "Touchez une barre pour ouvrir les courses de ce jour. Les onglets changent distance, durée et calories ; le bouton de droite affiche une courbe cumulée."),
            ("Résumé du mois", "Distance, durée et calories du mois choisi."),
            ("Tirer pour synchroniser", "Tirez l’écran vers le bas pour récupérer tout de suite les nouvelles courses d’Apple Santé."),
            help]
        case .log: return [
            ("Changer de mois", "Les flèches affichent les courses d’un autre mois."),
            ("Le mois en bref", "Distance totale et nombre de courses du mois choisi."),
            ("Vos courses", "Touchez une course pour voir l’allure, la durée et plus. Vous pouvez aussi créer une carte à partager depuis cet écran."),
            help]
        case .calendar: return [
            ("Changer de mois", "Les flèches changent le mois."),
            ("Jours de course", "Les jours courus sont colorés, plus foncés pour les longues sorties. Touchez une date pour voir ses courses en dessous."),
            ("Résumé du mois", "Totaux du mois choisi."),
            ("Jour choisi", "Les courses de la date choisie s’affichent ici."),
            help]
        case .share: return [
            ("Que partager", "Choisissez une unité : une course, ou une semaine, un mois, un trimestre, une année."),
            ("Choisir la période", "Les flèches mènent aux courses ou périodes précédentes."),
            ("Couleur du texte", "Choisissez un texte noir ou blanc selon votre photo de fond."),
            ("Choisir une mise en page", "Touchez une mise en page pour choisir une photo de fond. Après ✓, pincez pour redimensionner et pivoter, faites glisser pour déplacer, puis enregistrez ou partagez. Les mises en page PRO demandent Pro."),
            help]
        case .settings: return [
            ("Apparence", "Choisissez le mode clair, sombre ou système et une couleur d’accent. Vos widgets la suivent."),
            ("Objectif mensuel", "Choisissez le type d’objectif — distance, calories ou durée — puis la cible et le nombre de courses par semaine."),
            ("Unités et langue", "Passez des km aux mi et changez la langue de l’app. Objectifs et cartes suivent la nouvelle unité."),
            ("Rappel quotidien", "Activez-le pour recevoir un rappel à une heure fixe. Changez l’heure sur la ligne en dessous une fois activé."),
            ("Connecter Apple Santé", "MyMileage lit vos courses dans Apple Santé. Sans connexion, touchez pour autoriser l’accès ; ensuite, touchez pour voir comment gérer les autorisations."),
            ("Ajouter d’autres apps", "Les courses de Garmin, Strava, Nike Run Club et apps similaires fonctionnent aussi. Activez Apple Santé dans les réglages de l’app : les courses passent par Santé jusqu’ici.\nex. Garmin Connect : Paramètres › Applications connectées › Apple Santé\nStrava : Paramètres › Applications, services et appareils › Santé"),
            ("Choisir les sources", "Si plusieurs apps enregistrent la même course, elle peut compter deux fois. Choisissez ici seulement les apps à utiliser. Sans choix, toutes les sources sont utilisées."),
            ("Synchroniser", "Dernière synchronisation. Touchez pour récupérer les nouvelles courses maintenant, ou tirez vers le bas sur le tableau de bord."),
            ("Widgets", "Choisissez un design de widget pour chaque taille. Pour en ajouter un, maintenez l’écran d’accueil, touchez + et cherchez MyMileage."),
            help]
        }
    }

    // MARK: 中文

    private static func zh(_ s: GuideScreen) -> S {
        let help = ("随时再看", "点这个按钮可以重新查看当前页面的指南。每个标签页都有自己的指南。")
        switch s {
        case .dashboard: return [
            ("切换月份", "用箭头查看之前的月份。默认显示本月。"),
            ("本月目标", "数字和圆环显示你离目标还有多远。目标可在 设置 › 每月目标 中修改。"),
            ("每日记录", "点柱子可打开当天的跑步记录。上方标签切换距离、时间和卡路里；右侧按钮显示累计曲线。"),
            ("本月汇总", "所选月份的距离、时间和卡路里合计。"),
            ("下拉同步", "向下拉动屏幕，立即从 Apple 健康获取新记录。"),
            help]
        case .log: return [
            ("切换月份", "用箭头查看其他月份的记录。"),
            ("本月概览", "所选月份的总距离和跑步次数。"),
            ("跑步记录", "点一条记录查看配速、时间等详情。在详情页也可以直接制作分享卡片。"),
            help]
        case .calendar: return [
            ("切换月份", "用箭头切换月份。"),
            ("跑步日", "跑过的日子会着色，跑得越多颜色越深。点日期可在下方查看当天记录。"),
            ("本月汇总", "所选月份的合计。"),
            ("所选日期", "所选日期的跑步记录显示在这里。"),
            help]
        case .share: return [
            ("分享什么", "选择单位：单次跑步，或一周、一月、一季、一年。"),
            ("选择时间段", "用箭头切换到之前的跑步或时间段。"),
            ("文字颜色", "根据背景照片选择黑色或白色文字。"),
            ("选择版式", "点一个版式选择背景照片。点 ✓ 后双指缩放、旋转，拖动调整位置，然后保存或分享。带 PRO 标记的版式需要 Pro。"),
            help]
        case .settings: return [
            ("外观", "选择浅色、深色或跟随系统，以及强调色。小组件也会同步。"),
            ("每月目标", "选择目标类型（距离、卡路里或时间），再设定目标值和每周跑几次。"),
            ("单位和语言", "切换公里/英里和应用语言。目标和分享卡片会使用新单位。"),
            ("每日提醒", "开启后会在设定时间提醒你跑步。开启后在下一行修改时间。"),
            ("连接 Apple 健康", "MyMileage 从 Apple 健康读取跑步记录。未连接时点此授权；连接后点此查看如何管理权限。"),
            ("接入其他应用", "Garmin、Strava、Nike Run Club 等应用的记录也可以导入。在该应用设置中开启 Apple 健康，记录会经由健康 App 同步到这里。\n例：Garmin Connect：设置 › 已连接的应用 › Apple 健康\nStrava：设置 › 应用程序、服务和设备 › 健康"),
            ("选择数据来源", "多个应用记录同一次跑步时可能会重复计算。在这里只选择要导入的应用。不选则使用全部来源。"),
            ("同步", "上次同步时间。点击立即获取新记录，也可以在仪表盘下拉。"),
            ("小组件", "为每种尺寸选择小组件样式。添加方法：长按主屏幕，点 +，找到 MyMileage。"),
            help]
        }
    }

    // MARK: Español

    private static func es(_ s: GuideScreen) -> S {
        let help = ("Verlo de nuevo", "Toca este botón cuando quieras para repetir la guía de esta pantalla. Cada pestaña tiene la suya.")
        switch s {
        case .dashboard: return [
            ("Cambiar de mes", "Usa las flechas para ver meses anteriores. Empiezas en el mes actual."),
            ("Objetivo del mes", "El número y el anillo muestran cuánto te falta. Cambia el objetivo en Ajustes › Objetivo mensual."),
            ("Carreras diarias", "Toca una barra para abrir las carreras de ese día. Las pestañas cambian distancia, tiempo y calorías; el botón de la derecha muestra una línea acumulada."),
            ("Resumen del mes", "Distancia, tiempo y calorías del mes elegido."),
            ("Desliza para sincronizar", "Desliza la pantalla hacia abajo para traer al instante las nuevas carreras de Apple Salud."),
            help]
        case .log: return [
            ("Cambiar de mes", "Usa las flechas para ver las carreras de otro mes."),
            ("El mes de un vistazo", "Distancia total y número de carreras del mes elegido."),
            ("Tus carreras", "Toca una carrera para ver ritmo, tiempo y más. Desde ahí también puedes crear una tarjeta para compartir."),
            help]
        case .calendar: return [
            ("Cambiar de mes", "Usa las flechas para cambiar de mes."),
            ("Días con carrera", "Los días que corriste se colorean, más oscuros si corriste más. Toca una fecha para ver sus carreras abajo."),
            ("Resumen del mes", "Totales del mes elegido."),
            ("Día elegido", "Aquí aparecen las carreras de la fecha elegida."),
            help]
        case .share: return [
            ("Qué compartir", "Elige una unidad: una carrera, o una semana, mes, trimestre o año."),
            ("Elegir el periodo", "Usa las flechas para ir a carreras o periodos anteriores."),
            ("Color del texto", "Elige texto negro o blanco según tu foto de fondo."),
            ("Elegir un diseño", "Toca un diseño para elegir una foto de fondo. Tras ✓, pellizca para cambiar tamaño y girar, arrastra para mover, y guarda o comparte. Los diseños PRO requieren Pro."),
            help]
        case .settings: return [
            ("Apariencia", "Elige modo claro, oscuro o del sistema y un color de acento. Tus widgets lo siguen."),
            ("Objetivo mensual", "Elige el tipo de objetivo —distancia, calorías o tiempo— y fija la meta y cuántas carreras por semana."),
            ("Unidades e idioma", "Cambia entre km y mi y el idioma de la app. Objetivos y tarjetas usan la nueva unidad."),
            ("Recordatorio diario", "Actívalo para recibir un aviso a una hora fija. Cambia la hora en la fila de abajo una vez activado."),
            ("Conectar Apple Salud", "MyMileage lee tus carreras de Apple Salud. Si no está conectado, toca para permitir el acceso; después, toca para ver cómo gestionar los permisos."),
            ("Añadir otras apps", "También sirven las carreras de Garmin, Strava, Nike Run Club y apps similares. Activa Apple Salud en los ajustes de esa app y las carreras llegan aquí a través de Salud.\np. ej. Garmin Connect: Ajustes › Aplicaciones conectadas › Apple Salud\nStrava: Ajustes › Aplicaciones, servicios y dispositivos › Salud"),
            ("Elegir fuentes de datos", "Si varias apps registran la misma carrera, puede contar dos veces. Elige aquí solo las apps que quieres usar. Sin selección se usan todas las fuentes."),
            ("Sincronizar", "Última sincronización. Toca para traer carreras nuevas ahora, o desliza hacia abajo en el Panel."),
            ("Widgets", "Elige un diseño de widget para cada tamaño. Para añadirlo, mantén pulsada la pantalla de inicio, toca + y busca MyMileage."),
            help]
        }
    }
}
