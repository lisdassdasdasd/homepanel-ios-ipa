import SwiftUI
import Foundation

// 飞牛 NAS(fnOS) 状态卡：数据来自门户侧 /nas.json（由 App 每 5 秒刷新）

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

private struct NasDiskTemp: Decodable {
    let label: String?
    let tempC: Double?

    enum CodingKeys: String, CodingKey {
        case label
        case tempC = "temp_c"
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
    let cpuTemp: Double?
    let diskTemp: Double?
    let diskTemps: [NasDiskTemp]?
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
        case cpuTemp = "cpu_temp_c"
        case diskTemp = "disk_temp_c"
        case diskTemps = "disk_temps"
        case disks
    }
}

final class NasStatus: ObservableObject {
    @Published var online: Bool? = nil
    @Published var checked: String = ""
    @Published var clock: String = ""
    @Published var uptime: Double? = nil
    @Published var cpu: Double? = nil
    @Published var load1: Double? = nil
    @Published var memPct: Double? = nil
    @Published var memUsed: Double? = nil
    @Published var memTotal: Double? = nil
    @Published var rx: Double? = nil
    @Published var tx: Double? = nil
    @Published var cpuTemp: Double? = nil
    @Published var diskTemp: Double? = nil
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
        req.setValue("HomePanel/1.7 (iPhone)", forHTTPHeaderField: "User-Agent")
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
            if checked.count >= 19 {
                clock = String(checked.suffix(8))
            } else {
                clock = checked
            }
            uptime = p.uptime
            cpu = p.cpu
            load1 = p.load1
            memPct = p.memPct
            memUsed = p.memUsed
            memTotal = p.memTotal
            rx = p.rx
            tx = p.tx
            cpuTemp = p.cpuTemp
            diskTemp = p.diskTemp
            if diskTemp == nil, let list = p.diskTemps {
                diskTemp = list.compactMap { $0.tempC }.max()
            }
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
        if let l = ns.load1 { parts.append(String(format: "负载 %.2f", l)) }
        if let t = ns.cpuTemp { parts.append(String(format: "CPU %.0f°C", t)) }
        if !ns.diskText.isEmpty { parts.append("/vol1 \(ns.diskText)") }
        return parts.isEmpty ? "等待门户回传状态" : parts.joined(separator: " · ")
    }

    private var uptimeText: String {
        guard let sec = ns.uptime else { return "—" }
        let days = Int(sec) / 86400
        let hours = (Int(sec) % 86400) / 3600
        if days > 0 { return "\(days)天\(hours)时" }
        return "\(hours)时"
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

    private func temp(_ v: Double?) -> String {
        guard let v = v else { return "—" }
        return String(format: "%.0f°C", v)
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

                VStack(alignment: .trailing, spacing: 4) {
                    Text(uptimeText)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("已运行")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            HStack(spacing: 0) {
                metric(title: "时间", value: ns.clock.isEmpty ? "—" : ns.clock, tint: Color(hex: 0x94A3B8))
                metric(title: "CPU", value: pct(ns.cpu), tint: Color(hex: 0x60A5FA))
                metric(title: memDetail, value: pct(ns.memPct), tint: Color(hex: 0xA78BFA))
                metric(title: "硬盘温度", value: temp(ns.diskTemp), tint: Color(hex: 0xFB923C))
                metric(title: "硬盘使用量", value: pct(ns.diskPct), tint: Color(hex: 0x34D399))
            }
        }
        .padding(.horizontal, 13)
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
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(tint.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.25), value: value)
    }
}
