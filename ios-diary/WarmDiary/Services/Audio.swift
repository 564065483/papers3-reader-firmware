import AVFoundation
import Observation

/// 录音：AAC 单声道 m4a，直接写入本地 Media 目录。
@Observable
final class AudioRecorder {
    var isRecording = false
    var elapsed: TimeInterval = 0
    var levels: [Float] = []

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var fileName: String?

    func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        let file = MediaStore.newFile(ext: "m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let r = try AVAudioRecorder(url: file.url, settings: settings)
        r.isMeteringEnabled = true
        guard r.record() else { throw CocoaError(.fileWriteUnknown) }

        recorder = r
        fileName = file.name
        elapsed = 0
        levels = []
        isRecording = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        guard let r = recorder else { return }
        r.updateMeters()
        let db = r.averagePower(forChannel: 0)
        let level = max(0, min(1, (db + 50) / 50))
        levels.append(level)
        if levels.count > 80 { levels.removeFirst(levels.count - 80) }
        elapsed = r.currentTime
    }

    /// 结束录音，返回文件名和时长。
    func stop() -> (fileName: String, duration: TimeInterval)? {
        timer?.invalidate()
        timer = nil
        guard let r = recorder, let name = fileName else { return nil }
        let duration = r.currentTime
        r.stop()
        recorder = nil
        fileName = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return (name, duration)
    }

    func cancel() {
        if let result = stop() { MediaStore.delete(result.fileName) }
    }
}

/// 全局唯一的播放器，保证同一时间只播放一段语音。
@Observable
final class AudioPlayer {
    var playingName: String?
    var progress: Double = 0

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func toggle(_ name: String) {
        if playingName == name {
            stop()
            return
        }
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: MediaStore.url(name))
            p.prepareToPlay()
            p.play()
            player = p
            playingName = name
            progress = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self, let p = self.player else { return }
                self.progress = p.duration > 0 ? p.currentTime / p.duration : 0
                if !p.isPlaying { self.stop() }
            }
        } catch {
            stop()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        playingName = nil
        progress = 0
    }
}
