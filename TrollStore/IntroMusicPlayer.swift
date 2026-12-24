import AVFoundation

/// A short original electronic synth loop generated in-app. It uses no third-party recording.
final class IntroMusicPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()

    func start() {
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? audioSession.setActive(true)
        let sampleRate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleRate * 4)),
              let channels = buffer.floatChannelData else { return }

        let frameCount = Int(sampleRate * 4)
        buffer.frameLength = AVAudioFrameCount(frameCount)
        let notes: [Double] = [55.0, 65.41, 82.41, 110.0, 82.41, 73.42, 98.0, 82.41]

        for frame in 0..<frameCount {
            let time = Double(frame) / sampleRate
            let beat = time.truncatingRemainder(dividingBy: 0.5)
            let kickEnvelope = beat < 0.12 ? exp(-beat * 24.0) : 0.0
            let kick = sin(2.0 * Double.pi * (48.0 - beat * 90.0) * time) * kickEnvelope * 0.24
            let note = notes[Int(time / 0.5) % notes.count]
            let localTime = time.truncatingRemainder(dividingBy: 0.5)
            let fade = min(1.0, localTime * 18.0) * min(1.0, (0.5 - localTime) * 18.0)
            let bass = sin(2.0 * Double.pi * note * time) * 0.10
            let sparkle = sin(2.0 * Double.pi * note * 4.0 * time) * 0.035 * fade
            let sample = Float(kick + bass + sparkle)
            channels[0][frame] = sample
            channels[1][frame] = sample * 0.94
        }

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.28
        do {
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
        } catch {
            engine.detach(player)
        }
    }

    func stop() {
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}
