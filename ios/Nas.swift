import SwiftUI
import Foundation

// NAS card source. Appended by tool/build_unsigned_ipa.sh into the single-file build.

private struct NasDisk: Decodable {
    let path: String?
    let totalGB: Double?
    let usedGB: Double?
    let usedPct: Double?

    enum CodingKeys: String, CodingKey {
        case path
        case totalGB = "total_gb"
        case usedGB = "used_gb"
        case usedPct = "used_pct"
    }
}

private struct NasPayload: Decodable {
    let online: Bool
    let checked: String?
    let uptime: Double?
    let cpu: Double?
    let load1: Double?
    let memPct: Double?
    let memUsed: Double?
    let memTotal: Double?
    let rx: Double?
    let tx: Double?
    let temp: Double?
    let disks: [NasDisk]?

    enum CodingKeys: String, CodingKey {
        case online
        case checked = "checked_at"
        case uptime = "uptime_sec"
        case cpu = "cpu_pct"
        case load1
        case memPct = "mem_pct"
        case memUsed = "mem_used_mb"
        case memTotal = "mem_total_mb"
        case rx = "rx_kbps"
        case tx = "tx_kbps"
        case temp = "temp_c"
        case disks
    }
}

final class NasStatus: ObservableObject {
    @Published var online: Bool? = nil
    @Published var checked: String = ""
    @Published var uptime: Double? = nil
    @Published var cpu: Double? = nil
    @Published var load1: Double? = nil
    @Published var memPct: Double? = nil
    @Published var memUsed: Double? = nil
    @Published var memTotal: Double? = nil
    @Published var rx: Double? = nil
    @Published var tx: Double? = nil
    @Published var temp: Double? = nil
    @Published var diskPct: Double? = nil
    @Published var diskText: String = ""
    @Published var error: String = ""

    func refresh(user: String, pass: String) async {
        guard let u = URL(string: "https://panel.\(Catalog.portalHost)/nas.json") else {
            error = "地址无效"
            return
        }
        var req = URLRequest(url: u)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("HomePanel/1.6 (iPhone)", forHTTPHeaderField: "User-Agent")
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
            let p = try JSONDecoder().decode(NasPayload.self, from: data)
            online = p.online
            checked = p.checked ?? ""
            uptime = p.uptime
            cpu = p.cpu
            load1 = p.load1
            memPct = p.memPct
            memUsed = p.memUsed
            memTotal = p.memTotal
            rx = p.rx
            tx = p.tx
            temp = p.temp
            if let d = p.disks?.first {
                diskPct = d.usedPct
                if let used = d.usedGB, let total = d.totalGB {
                    diskText = String(format: "%.1f/%.1f T", used / 1000.0, total / 1000.0)
                }
            }
            error = ""
        } catch {
            online = nil
            self.error = Probe.text(for: error)
        }
    }
}

struct NasBar: View {
    @EnvironmentObject var vault: Vault
    @StateObject private var ns = NasStatus()
    @State private var pulse = false

    private var okColor: Color {
        switch ns.online {
        case .some(true): return Color(hex: 0x38BDF8)
        case .some(false): return Color(hex: 0xFF5A5F)
        case .none: return Color(hex: 0xFFC53D)
        }
    }

    private var statusText: String {
        switch ns.online {
        case .some(true): return "在线"
        case .some(false): return "离线"
        case .none: return ns.error.isEmpty ? "读取中" : "未取到"
        }
    }

    private var detailText: String {
        if !ns.error.isEmpty { return ns.error }
        var parts: [String] = []
        if let t = ns.temp { parts.append(String(format: "%.0f°C", t)) }
        if let l = ns.load1 { parts.append(String(format: "负载 %.2f", l)) }
        if !ns.checked.isEmpty { parts.append(ns.checked) }
        return parts.isEmpty ? "等待门户回传状态" : parts.joined(separator: " · ")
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
        guard let used = ns.memUsed, let total = ns.memTotal, total > 0 else { return "内存" }
        return String(format: "内存 %.1f/%.0fG", used / 1024.0, total / 1024.0)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                ZStack {
                    if ns.online == true {
                        Circle()
                            .stroke(okColor, lineWidth: 5)
                            .frame(width: 44, height: 44)
                            .scaleEffect(pulse ? 1.6 : 1.0)
                            .opacity(pulse ? 0.0 : 0.55)
                            .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: pulse)
                    }
                    Circle()
                        .fill(LinearGradient(colors: [Color(hex: 0x0EA5E9), Color(hex: 0x7DD3FC)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "externaldrive.connected.to.line.below")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("飞牛 NAS")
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
                        .foregroundStyle(ns.error.isEmpty ? Color.white.opacity(0.55) : Color(hex: 0xFF8A8E))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(pct(ns.diskPct))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(ns.diskText.isEmpty ? "/vol1 占用" : "/vol1 \(ns.diskText)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.45))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12)).frame(width: 52, height: 4)
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: 0x38BDF8), Color(hex: 0x0EA5E9)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(3, 52 * CGFloat(min(1.0, (ns.diskPct ?? 0) / 100.0))), height: 4)
                            .animation(.easeInOut(duration: 0.4), value: ns.diskPct)
                    }
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            HStack(spacing: 0) {
                metric(title: "CPU", value: pct(ns.cpu), tint: Color(hex: 0x60A5FA))
                metric(title: memDetail, value: pct(ns.memPct), tint: Color(hex: 0xA78BFA))
                metric(title: "↓ 下载", value: speed(ns.rx), tint: Color(hex: 0x34D399))
                metric(title: "↑ 上传", value: speed(ns.tx), tint: Color(hex: 0xFBBF24))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x0F2330), Color(hex: 0x0B1B26)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(okColor.opacity(0.28), lineWidth: 1)
                )
        )
        .onAppear { pulse = true }
        .task {
            await ns.refresh(user: vault.username, pass: vault.password)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)
                if Task.isCancelled { break }
                await ns.refresh(user: vault.username, pass: vault.password)
            }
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
}
