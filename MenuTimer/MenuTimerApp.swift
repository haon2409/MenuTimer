import SwiftUI
import AVFoundation
import Combine

@main
struct MenuTimerApp: App {
    @StateObject private var timerManager = TimerManager()
    
    var body: some Scene {
        MenuBarExtra {
            MenuView(timerManager: timerManager)
        } label: {
            if let shortest = timerManager.shortestTimer {
                timerIconImage(for: shortest.timeString)
            } else {
                systemIconImage(named: "stopwatch")
            }
        }
        .menuBarExtraStyle(.window)
    }
    
    // Render icon đồng hồ màu vàng (trạng thái chờ) - Tùy chỉnh size và frame tại đây
    @MainActor
    private func systemIconImage(named name: String) -> Image {
        let view = ZStack {
            Image(systemName: name)
                .font(.system(size: 16, weight: .regular)) // Chỉnh độ to của icon tại đây
                .foregroundColor(.yellow)
        }
        .frame(width: 26, height: 18) // Chỉnh kích thước khung chứa tại đây
        
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2.0
        
        if let nsImage = renderer.nsImage {
            nsImage.isTemplate = false
            return Image(nsImage: nsImage)
        }
        
        return Image(systemName: name)
    }
    
    // Render View (chữ đếm ngược + viền chữ nhật) thành NSImage cho MenuBarExtra
    @MainActor
    private func timerIconImage(for timeString: String) -> Image {
        let view = ZStack {
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color.white, lineWidth: 1)
            
            Text(timeString)
                .foregroundColor(.yellow)
                .font(.system(size: 13, weight: .regular))
                .monospacedDigit()
        }
        .frame(width: 52, height: 18)
        
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2.0
        
        if let nsImage = renderer.nsImage {
            nsImage.isTemplate = false
            return Image(nsImage: nsImage)
        }
        
        return Image(systemName: "stopwatch")
    }
}

// MARK: - Menu View (Giao diện chính tách rời để quản lý đóng/mở)
struct MenuView: View {
    @ObservedObject var timerManager: TimerManager
    @Environment(\.dismiss) private var dismiss
    
    @State private var isAddingCustom = false
    @State private var customMinutesText = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            
            // Danh sách các timer đang chạy
            if !timerManager.timers.isEmpty {
                ForEach(timerManager.timers) { timer in
                    ActiveTimerView(timer: timer, manager: timerManager)
                }
                Divider()
            }
            
            // Danh sách các mốc thời gian cố định
            ForEach([1, 3, 5, 10, 15, 20, 30, 45, 60], id: \.self) { min in
                Button(action: {
                    timerManager.addTimer(minutes: min)
                    dismiss()
                }) {
                    Text(min == 60 ? "1 hr" : "\(min) min")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .onHover { isHovered in
                    if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
            
            Divider()
            
            // Khối xử lý nhập thời gian tuỳ chỉnh (+)
            if isAddingCustom {
                HStack(spacing: 6) {
                    TextField("Số phút", text: $customMinutesText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .onSubmit { addCustomTimer() }
                    
                    Button("Thêm") { addCustomTimer() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .onHover { isHovered in
                        if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                    }
                    
                    Button("✕") {
                        isAddingCustom = false
                        customMinutesText = ""
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .onHover { isHovered in
                        if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                    }
                }
            } else {
                Button("+") {
                    isAddingCustom = true
                }
                .buttonStyle(.plain)
                .focusable(false)
                .onHover { isHovered in
                    if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
            
            Divider()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .keyboardShortcut("q")
            .onHover { isHovered in
                if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        .padding(10)
        .frame(width: 190)
    }
    
    private func addCustomTimer() {
        if let mins = Int(customMinutesText), mins > 0 {
            timerManager.addTimer(minutes: mins)
            customMinutesText = ""
            isAddingCustom = false
            dismiss()
        }
    }
}

// MARK: - Views
struct ActiveTimerView: View {
    @ObservedObject var timer: TimerModel
    @ObservedObject var manager: TimerManager
    
    var body: some View {
        HStack(spacing: 6) {
            Text("\(timer.originalMinutes) min: \(timer.timeString)")
                .font(.system(size: 13, design: .monospaced))
                .lineLimit(1)
            
            Spacer(minLength: 4)
            
            Button(timer.isPaused ? "▶️" : "⏸️") {
                timer.isPaused.toggle()
            }
            .buttonStyle(.plain)
            .focusable(false)
            .onHover { isHovered in
                if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            
            Button("❌") {
                manager.cancelTimer(id: timer.id)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .onHover { isHovered in
                if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered in
            if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

// MARK: - Models
class TimerModel: Identifiable, ObservableObject {
    let id = UUID()
    let originalMinutes: Int
    @Published var remainingSeconds: Int
    @Published var isPaused = false
    
    init(minutes: Int) {
        self.originalMinutes = minutes
        self.remainingSeconds = minutes * 60
    }
    
    var timeString: String {
        let m = remainingSeconds / 60
        let s = remainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - Manager Logic
class TimerManager: ObservableObject {
    @Published var timers: [TimerModel] = []
    private var globalTimer: Timer?
    private var audioPlayer: AVAudioPlayer?
    
    func addTimer(minutes: Int) {
        timers.append(TimerModel(minutes: minutes))
        startGlobalTimerIfNeeded()
    }
    
    func cancelTimer(id: UUID) {
        timers.removeAll { $0.id == id }
        if timers.isEmpty { stopGlobalTimer() }
    }
    
    private func startGlobalTimerIfNeeded() {
        guard globalTimer == nil else { return }
        
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.globalTimer = timer
    }
    
    private func stopGlobalTimer() {
        globalTimer?.invalidate()
        globalTimer = nil
    }
    
    private func tick() {
        self.objectWillChange.send()
        
        var finishedIDs: [UUID] = []
        
        for timer in timers where !timer.isPaused {
            if timer.remainingSeconds > 0 {
                timer.remainingSeconds -= 1
                if timer.remainingSeconds == 0 {
                    finishedIDs.append(timer.id)
                }
            }
        }
        
        if !finishedIDs.isEmpty {
            playAlertSound()
            timers.removeAll { finishedIDs.contains($0.id) }
        }
        
        if timers.isEmpty {
            stopGlobalTimer()
        }
    }
    
    var shortestTimer: TimerModel? {
        timers.filter { $0.remainingSeconds > 0 }.min(by: { $0.remainingSeconds < $1.remainingSeconds })
    }
    
    private func playAlertSound() {
        guard let url = Bundle.main.url(forResource: "alert", withExtension: "mp3") else {
            print("Không tìm thấy tệp alert.mp3 trong dự án.")
            return
        }
        
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.volume = 1.0
            audioPlayer?.numberOfLoops = 1
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
        } catch {
            print("Lỗi phát nhạc: \(error.localizedDescription)")
        }
    }
}
