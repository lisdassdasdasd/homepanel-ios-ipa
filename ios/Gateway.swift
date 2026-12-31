import SwiftUI
import Foundation

// MARK: - G100P 光猫运行状态（数据来自门户侧 /status.json）

private struct GwPayload: Decodable {
    let online: Bool
    let latency: Int?
    let uptime: Double?
    let checked: String?
    let history: [Int]?
    let cpu: Double?
    let mem: Double?
    let memUsed: Double?
    let memTotal: Double?
    let rx: Double?
    let tx: Double?
    let metricsAt: String?
    let metricsNote: String?

    enum CodingKeys: String, CodingKey {
        case online
        case latency = "latency_ms"
        case uptime = "uptime_24h"
        case checked = "checked_at"
        case history
        case cpu = "cpu_pct"
        case mem = "mem_pct"
        case memUsed = "mem_used_mb"
        case memTotal = "mem_total_mb"
        case rx = "rx_kbps"
        case tx = "tx_kbps"
        case metricsAt = "metrics_at"
        case metricsNote = "metrics_note"
    }
}

final class GatewayStatus: ObservableObject {
    @Published var online: Bool? = nil
    @Published var latency: Int? = nil
    @Published var uptime: Double? = nil
    @Published var checked: String = ""
    @Published var history: [Int] = []
    @Published var cpu: Double? = nil
    @Published var mem: Double? = nil
    @Published var memUsed: Double? = nil
    @Published var memTotal: Double? = nil
    @Published var rx: Double? = nil
    @Published var tx: Double? = nil
    @Published var metricsAt: String = ""
    @Published var metricsNote: String = ""
    @Published var error: String = ""

    func refresh(user: String, pass: String) async {
        guard let u = URL(string: "https://panel.\(Catalog.portalHost)/status.json") else {
            error = "地址无效"
            return
        }
        var req = URLRequest(url: u)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("HomePanel/1.5 (iPhone)", forHTTPHeaderField: "User-Agent")
        if !user.isEmpty {
            let token = Data("\(user):\(pass)".utf8).base64EncodedString()
            req.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                error = "无 HTTP 响应"
                return
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                online = nil
                error = "HTTP \(http.statusCode) 账号密码不对"
                return
            }
            guard http.statusCode == 200 else {
                online = nil
                error = "HTTP \(http.statusCode)"
                return
            }
            let p = try JSONDecoder().decode(GwPayload.self, from: data)
            online = p.online
            latency = p.latency
            uptime = p.uptime
            checked = p.checked ?? ""
            history = p.history ?? []
            cpu = p.cpu
            mem = p.mem
            memUsed = p.memUsed
            memTotal = p.memTotal
            rx = p.rx
            tx = p.tx
            metricsAt = p.metricsAt ?? ""
            metricsNote = p.metricsNote ?? ""
            error = ""
        } catch {
            online = nil
            self.error = Probe.text(for: error)
        }
    }
}

struct GatewayBar: View {
    @EnvironmentObject var vault: Vault
    @StateObject private var gw = GatewayStatus()
    @State private var pulse = false
    @State private var ticking = false

    private var okColor: Color {
        switch gw.online {
        case .some(true): return Color(hex: 0x34D399)
        case .some(false): return Color(hex: 0xFF5A5F)
        case .none: return Color(hex: 0xFFC53D)
        }
    }

    private var statusText: String {
        switch gw.online {
        case .some(true): return "在线"
        case .some(false): return "离线"
        case .none: return gw.error.isEmpty ? "读取中" : "未取到"
        }
    }

    private var detailText: String {
        if !gw.error.isEmpty { return gw.error }
        var parts: [String] = []
        if let ms = gw.latency { parts.append("隧道 \(ms) ms") }
        if !gw.checked.isEmpty { parts.append(gw.checked) }
        if gw.cpu == nil && !gw.metricsNote.isEmpty { parts.append("指标待账号") }
        return parts.isEmpty ? "等待门户回传状态" : parts.joined(separator: " · ")
    }

    private var uptimeText: String {
        guard let u = gw.uptime else { return "—" }
        return String(format: "%.1f%%", u)
    }

    private func pct(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return String(format: "%.0f%%", v)
    }

    private func speed(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        if v >= 1024 * 1024 { return String(format: "%.1f MB/s", v / 1024 / 1024) }
        if v >= 1024 { return String(format: "%.0f KB/s", v / 1024) }
        return String(format: "%.0f B/s", v)
    }

    private var memDetail: String {
        guard let used = gw.memUsed, let total = gw.memTotal, total > 0 else { return "内存" }
        return String(format: "内存 %.0f/%.0fM", used, total)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    if gw.online == true {
                        Circle()
                            .stroke(okColor, lineWidth: 5)
                            .frame(width: 44, height: 44)
                            .scaleEffect(pulse ? 1.6 : 1.0)
                            .opacity(pulse ? 0.0 : 0.55)
                            .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: pulse)
                    }
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0x10B981), Color(hex: 0x6EE7B7)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("G100P 光猫")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(statusText)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(okColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(okColor.opacity(0.16)))
                    }
                    Text(detailText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(gw.error.isEmpty ? Color.white.opacity(0.55) : Color(hex: 0xFF8A8E))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(uptimeText)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("24h 可用")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.45))
                    sparkline
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            HStack(spacing: 0) {
                metric(title: "CPU", value: pct(gw.cpu), tint: Color(hex: 0x60A5FA))
                metric(title: memDetail, value: pct(gw.mem), tint: Color(hex: 0xA78BFA))
                metric(title: "↓ 下载", value: speed(gw.rx), tint: Color(hex: 0x34D399))
                metric(title: "↑ 上传", value: speed(gw.tx), tint: Color(hex: 0xFBBF24))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x11203A), Color(hex: 0x0E1A30)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(okColor.opacity(0.28), lineWidth: 1)
                )
        )
        .onAppear { pulse = true }
        .task {
            ticking = true
            await gw.refresh(user: vault.username, pass: vault.password)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)
                if Task.isCancelled { break }
                await gw.refresh(user: vault.username, pass: vault.password)
            }
            ticking = false
        }
    }

    private func metric(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(tint.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.25), value: value)
    }

    private var sparkline: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(Array(gw.history.suffix(26).enumerated()), id: \.offset) { pair in
                RoundedRectangle(cornerRadius: 1)
                    .fill(pair.element == 1 ? Color(hex: 0x34D399).opacity(0.85) : Color(hex: 0xFF5A5F))
                    .frame(width: 2.5, height: 13)
            }
            if gw.history.isEmpty {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 26, height: 3)
            }
        }
        .frame(height: 13)
    }
}
