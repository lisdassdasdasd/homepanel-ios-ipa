import SwiftUI
import WebKit
import Security
import Foundation

// MARK: - 主题

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

enum Theme {
    static let bg = Color(hex: 0x0A1424)
    static let card = Color(hex: 0x14243C)
    static let stroke = Color.white.opacity(0.06)
}

// MARK: - 数据

struct ServiceItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let urlString: String
    let symbol: String
    let tint1: Color
    let tint2: Color
}

struct ServiceGroup: Identifiable {
    let id: String
    let title: String
    let dot: Color
    let items: [ServiceItem]
}

enum Catalog {
    static let portalHost = "47.250.143.142.nip.io"

    static func url(_ host: String, path: String = "/") -> String {
        "https://\(host).\(portalHost)\(path)"
    }

    static let groups: [ServiceGroup] = [
        ServiceGroup(id: "net", title: "家庭网络", dot: Color(hex: 0x3BA7FF), items: [
            ServiceItem(id: "g100p", title: "光猫 G100P", subtitle: "FerroOS · 拨号与 Wi-Fi",
                        urlString: url("g100p", path: "/ferro/"), symbol: "wifi",
                        tint1: Color(hex: 0x2F7CF6), tint2: Color(hex: 0x5AD1FF)),
            ServiceItem(id: "mesh", title: "Mesh 节点 G7615", subtitle: "无线回程 · ZWRT",
                        urlString: url("mesh"), symbol: "antenna.radiowaves.left.and.right",
                        tint1: Color(hex: 0x2F7CF6), tint2: Color(hex: 0x5AD1FF)),
            ServiceItem(id: "fttr", title: "FTTR 子节点 G1612", subtitle: "光纤组网 · 电信网关",
                        urlString: url("fttr"), symbol: "network",
                        tint1: Color(hex: 0x2F7CF6), tint2: Color(hex: 0x5AD1FF))
        ]),
        ServiceGroup(id: "store", title: "存储与服务器", dot: Color(hex: 0xA97BFF), items: [
            ServiceItem(id: "fnos", title: "飞牛 NAS", subtitle: "fnOS 系统面板",
                        urlString: url("fnos"), symbol: "externaldrive.fill",
                        tint1: Color(hex: 0x8B5CF6), tint2: Color(hex: 0xC084FC)),
            ServiceItem(id: "zfile", title: "文件库 ZFile", subtitle: "网盘与目录浏览",
                        urlString: url("zfile"), symbol: "folder.fill",
                        tint1: Color(hex: 0x8B5CF6), tint2: Color(hex: 0xC084FC)),
            ServiceItem(id: "kuma", title: "在线监控 Kuma", subtitle: "设备在线状态",
                        urlString: url("kuma"), symbol: "waveform.path.ecg",
                        tint1: Color(hex: 0x8B5CF6), tint2: Color(hex: 0xC084FC)),
            ServiceItem(id: "panel", title: "网页版面板", subtitle: "Homepage 原版界面",
                        urlString: url("panel"), symbol: "square.grid.2x2.fill",
                        tint1: Color(hex: 0x8B5CF6), tint2: Color(hex: 0xC084FC))
        ]),
        ServiceGroup(id: "media", title: "影音与遥控", dot: Color(hex: 0xFF6B8A), items: [
            ServiceItem(id: "tv", title: "电视遥控", subtitle: "小米电视 · 按键与投屏",
                        urlString: url("tv"), symbol: "tv.fill",
                        tint1: Color(hex: 0xF43F5E), tint2: Color(hex: 0xFB7185)),
            ServiceItem(id: "mitv", title: "影视库 MiTV", subtitle: "客厅影视聚合",
                        urlString: url("mitv"), symbol: "film.fill",
                        tint1: Color(hex: 0xF43F5E), tint2: Color(hex: 0xFB7185)),
            ServiceItem(id: "iptv", title: "直播源 IPTV", subtitle: "频道与订阅接口",
                        urlString: url("iptv"), symbol: "dot.radiowaves.left.and.right",
                        tint1: Color(hex: 0xF43F5E), tint2: Color(hex: 0xFB7185))
        ]),
        ServiceGroup(id: "tools", title: "远程与工具", dot: Color(hex: 0x34D399), items: [
            ServiceItem(id: "tailscale", title: "Tailscale", subtitle: "节点与子网路由",
                        urlString: "https://login.tailscale.com/admin/machines", symbol: "shield.lefthalf.filled",
                        tint1: Color(hex: 0x10B981), tint2: Color(hex: 0x6EE7B7))
        ])
    ]

    static var all: [ServiceItem] { groups.flatMap { $0.items } }
}

enum ProbeState: Equatable {
    case unknown, online, offline
}

enum Probe {
    static func check(_ urlString: String, user: String, pass: String) async -> ProbeState {
        guard let u = URL(string: urlString) else { return .offline }
        var req = URLRequest(url: u)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 12
        req.setValue("HomePanel/1.0 (iPhone)", forHTTPHeaderField: "User-Agent")
        if !user.isEmpty {
            let token = Data("\(user):\(pass)".utf8).base64EncodedString()
            req.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return .offline }
            if (200..<400).contains(http.statusCode) { return .online }
            if http.statusCode == 405 { return .online }
            return .offline
        } catch {
            return .offline
        }
    }
}

// MARK: - 钥匙串

enum Keychain {
    static let service = "com.lisdass.homepanel"

    static func save(_ value: String, account: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - 账号

final class Vault: ObservableObject {
    @Published var username: String = ""
    @Published var password: String = ""
    @Published var remember: Bool = true
    @Published var ready: Bool = false

    private let userKey = "hp.user"
    private let rememberKey = "hp.remember"

    init() {
        load()
    }

    func load() {
        let d = UserDefaults.standard
        username = d.string(forKey: userKey) ?? ""
        if d.object(forKey: rememberKey) != nil {
            remember = d.bool(forKey: rememberKey)
        }
        if remember, let saved = Keychain.load(account: "password") {
            password = saved
        }
        ready = !username.isEmpty && !password.isEmpty
    }

    func apply(user: String, pass: String, remember: Bool) {
        username = user
        password = pass
        self.remember = remember
        let d = UserDefaults.standard
        d.set(user, forKey: userKey)
        d.set(remember, forKey: rememberKey)
        if remember {
            Keychain.save(pass, account: "password")
        } else {
            Keychain.delete(account: "password")
        }
        ready = !user.isEmpty && !pass.isEmpty
    }
}

// MARK: - 在线状态

final class LiveStatus: ObservableObject {
    @Published var states: [String: ProbeState] = [:]
    @Published var busy: Bool = false
    @Published var updated: Date? = nil

    @MainActor
    func refresh(user: String, pass: String) async {
        if busy { return }
        busy = true
        var result: [String: ProbeState] = [:]
        await withTaskGroup(of: (String, ProbeState).self) { group in
            for item in Catalog.all {
                let u = item.urlString
                let id = item.id
                group.addTask {
                    (id, await Probe.check(u, user: user, pass: pass))
                }
            }
            for await pair in group {
                result[pair.0] = pair.1
            }
        }
        states = result
        updated = Date()
        busy = false
    }
}

// MARK: - 组件

struct ServiceCard: View {
    let item: ServiceItem
    let state: ProbeState

    private var dotColor: Color {
        switch state {
        case .online: return Color(hex: 0x34D399)
        case .offline: return Color(hex: 0xFF5A5F)
        case .unknown: return Color.white.opacity(0.25)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [item.tint1, item.tint2],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: item.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(item.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }
}

struct WebView: UIViewRepresentable {
    let urlString: String
    let user: String
    let pass: String

    func makeCoordinator() -> Coordinator {
        Coordinator(user: user, pass: pass)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = false
        wv.backgroundColor = UIColor(Theme.bg)

        guard let u = URL(string: urlString) else { return wv }
        var req = URLRequest(url: u)
        if !user.isEmpty {
            let token = Data("\(user):\(pass)".utf8).base64EncodedString()
            req.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        wv.load(req)
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let user: String
        let pass: String

        init(user: String, pass: String) {
            self.user = user
            self.pass = pass
        }

        func webView(_ webView: WKWebView,
                     didReceive challenge: URLAuthenticationChallenge,
                     completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            let method = challenge.protectionSpace.authenticationMethod
            if method == NSURLAuthenticationMethodHTTPBasic || method == NSURLAuthenticationMethodHTTPDigest {
                let cred = URLCredential(user: user, password: pass, persistence: .permanent)
                completionHandler(.useCredential, cred)
            } else {
                completionHandler(.performDefaultHandling, nil)
            }
        }
    }
}

struct WebSheet: View {
    let item: ServiceItem
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) private var dismiss
    @State private var reloadToken = 0

    var body: some View {
        NavigationStack {
            WebView(urlString: item.urlString, user: vault.username, pass: vault.password)
                .id(reloadToken)
                .navigationTitle(item.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("关闭") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            reloadToken += 1
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) private var dismiss

    @State private var user = ""
    @State private var pass = ""
    @State private var remember = true
    @State private var testText: String? = nil
    @State private var testing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("登录吉隆坡门户")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("账号").font(.footnote).foregroundStyle(.white.opacity(0.6))
                        TextField("home", text: $user)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("密码").font(.footnote).foregroundStyle(.white.opacity(0.6))
                        SecureField("密码", text: $pass)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                            .foregroundStyle(.white)
                    }

                    Toggle(isOn: $remember) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("记住密码").foregroundStyle(.white)
                            Text("存入 iOS 钥匙串，下次打开免输入")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    .tint(Color(hex: 0x3BA7FF))

                    if let t = testText {
                        Text(t)
                            .font(.footnote)
                            .foregroundStyle(t.hasPrefix("通过") ? Color(hex: 0x34D399) : Color(hex: 0xFF5A5F))
                    }

                    HStack(spacing: 10) {
                        Button {
                            testing = true
                            testText = nil
                            Task {
                                let st = await Probe.check(Catalog.url("panel"), user: user, pass: pass)
                                await MainActor.run {
                                    testText = st == .online ? "通过：门户可达，账号密码正确" : "失败：连不上或密码不对"
                                    testing = false
                                }
                            }
                        } label: {
                            Text(testing ? "测试中…" : "测试连接")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.2)))
                                .foregroundStyle(.white)
                        }
                        .disabled(testing)

                        Button {
                            vault.apply(user: user, pass: pass, remember: remember)
                            dismiss()
                        } label: {
                            Text("保存")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x2F7CF6)))
                                .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)

                    Text("所有入口共用这一套账号，改密码后在这里同步即可。")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.4))
                }
                .padding(18)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                user = vault.username
                pass = vault.password
                remember = vault.remember
            }
        }
    }
}

// MARK: - 主界面

struct RootView: View {
    @EnvironmentObject var vault: Vault
    @StateObject private var status = LiveStatus()
    @State private var showSettings = false
    @State private var active: ServiceItem? = nil

    private var onlineCount: Int {
        status.states.values.filter { $0 == .online }.count
    }

    private var offlineCount: Int {
        status.states.values.filter { $0 == .offline }.count
    }

    private var summaryText: String {
        if status.updated == nil { return "状态检测中…" }
        if offlineCount == 0 { return "全部 \(Catalog.all.count) 项在线" }
        return "\(onlineCount) 项在线 · \(offlineCount) 项异常"
    }

    private var summaryColor: Color {
        if status.updated == nil { return Color(hex: 0xFFC53D) }
        return offlineCount == 0 ? Color(hex: 0x34D399) : Color(hex: 0xFF5A5F)
    }

    private var timeText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: status.updated ?? Date())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                ForEach(Catalog.groups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Circle().fill(group.dot).frame(width: 6, height: 6)
                            Text(group.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                        }
                        ForEach(group.items) { item in
                            Button {
                                active = item
                            } label: {
                                ServiceCard(item: item, state: status.states[item.id] ?? .unknown)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Theme.bg.ignoresSafeArea())
        .refreshable { await reload() }
        .sheet(isPresented: $showSettings, onDismiss: { Task { await reload() } }) {
            SettingsSheet().environmentObject(vault)
        }
        .fullScreenCover(item: $active) { item in
            WebSheet(item: item).environmentObject(vault)
        }
        .task {
            if !vault.ready { showSettings = true }
            await reload()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Text("家里")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    Task { await reload() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.card))
                }
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.card))
                }
            }

            HStack(spacing: 6) {
                Circle().fill(summaryColor).frame(width: 7, height: 7)
                Text(summaryText)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(onlineCount)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("在线").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(timeText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Text(status.busy ? "正在检测…" : "下拉可刷新")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x152741), Color(hex: 0x11203A)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1))
            )
        }
    }

    private func reload() async {
        guard vault.ready else { return }
        await status.refresh(user: vault.username, pass: vault.passForUse)
    }
}

extension Vault {
    var passForUse: String { password }
}

// MARK: - 入口

@main
struct HomePanelApp: App {
    @StateObject private var vault = Vault()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(vault)
                .preferredColorScheme(.dark)
        }
    }
}
