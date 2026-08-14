import SwiftUI
import AVFoundation
import Combine

@main
struct MenuTimerApp: App {
    @StateObject private var timerManager = TimerManager()
    @State private var isAddingCustom = false
    @State private var customMinutesText = ""
    
    var body: some Scene {
        MenuBarExtra {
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
                    }) {
                        Text(min == 60 ? "1 hr" : "\(min) min")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false) // Tắt Focus Ring màu xanh
                }
                
                Divider()
                
                // Khối xử lý nhập thời gian tuỳ chỉnh (+)
                if isAddingCustom {
                    HStack(spacing: 6) {
                        TextField("Số phút", text: $customMinutesText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                            .onSubmit {
                                addCustomTimer()
                            }
                        
                        Button("Thêm") {
                            addCustomTimer()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        
                        Button("✕") {
                            isAddingCustom = false
                            customMinutesText = ""
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                    }
                } else {
                    Button("+ Tùy chỉnh...") {
                        isAddingCustom = true
                    }
                    .buttonStyle(.plain)
                    .focusable(false) // Tắt Focus Ring màu xanh
                }
                
                Divider()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .focusable(false) // Tắt Focus Ring màu xanh
                .keyboardShortcut("q")
            }
            .padding(10)
            .frame(width: 190)
            
        } label: {
            if let shortest = timerManager.shortestTimer {
                timerIconImage(for: shortest.timeString)
            } else {
                Image(systemName: "stopwatch")
            }
        }
        .menuBarExtraStyle(.window)
    }
    
    // Hàm thêm Timer tuỳ chỉnh từ ô nhập liệu
    private func addCustomTimer() {
        if let mins = Int(customMinutesText), mins > 0 {
            timerManager.addTimer(minutes: mins)
            customMinutesText = ""
            isAddingCustom = false
        }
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
            
            Button("❌") {
                manager.cancelTimer(id: timer.id)
            }
            .buttonStyle(.plain)
            .focusable(false)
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
        for i in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i)) {
                NSSound(named: "Glass")?.play()
            }
        }
    }
}
