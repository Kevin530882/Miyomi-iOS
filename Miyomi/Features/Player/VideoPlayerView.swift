import AVFoundation
import AVKit
import MediaPlayer
import SwiftUI
import UIKit

/// Native AVPlayer host with PiP support, videoGravity toggle, and custom HTTP headers.
private final class PlayerLayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct AVPlayerSurfaceView: UIViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity
    let onPiPControllerReady: (AVPictureInPictureController?) -> Void

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        if AVPictureInPictureController.isPictureInPictureSupported() {
            let pip = AVPictureInPictureController(playerLayer: view.playerLayer)
            pip?.canStartPictureInPictureAutomaticallyFromInline = true
            DispatchQueue.main.async {
                onPiPControllerReady(pip)
            }
        } else {
            DispatchQueue.main.async {
                onPiPControllerReady(nil)
            }
        }
        return view
    }

    func updateUIView(_ uiView: PlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = videoGravity
    }
}

/// Full-featured Miyomi iOS Video Player matching Android Round 5 & PiP parity:
/// - Double-tap left/right (-5s / +15s, configurable)
/// - Left vertical swipe brightness, right vertical swipe volume with vertical pill HUD
/// - Horizontal swipe scrubbing with target timestamp overlay
/// - Pinch to zoom/fill toggle ("Zoomed to fill" / "Original")
/// - Native PiP, playback speed, stream switching, audio/subtitle tracks, Next/Prev episode
/// - Live progress & viewing time persistence (90% completion threshold)
struct VideoPlayerView: View {
    let request: ActivePlaybackRequest

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var currentEpisode: EpisodeItem
    @State private var currentStream: VideoStream?
    @State private var availableStreams: [VideoStream]
    @State private var player: AVPlayer?
    @State private var pipController: AVPictureInPictureController?

    @State private var isPlaying = false
    @State private var currentTime: Double = 0
    @State private var duration: Double = 0
    @State private var showControls = true
    @State private var isZoomedToFill = false
    @State private var playbackRate: Float = 1.0

    // Transient HUD overlays.
    @State private var feedbackText: String?
    @State private var levelHUD: (icon: String, value: Float)?
    @State private var scrubPreviewSeconds: Double?
    @State private var gestureStartBrightness: CGFloat = 0.5
    @State private var gestureStartVolume: Float = 0.5
    @State private var dragStartTime: Double = 0
    @State private var dragAxis: DragAxis = .none

    // Track / Stream / Settings sheets.
    @State private var showStreamMenu = false
    @State private var showSpeedMenu = false
    @State private var showTracksSheet = false
    @State private var externalSubtitleID: String?
    @State private var externalSubtitleCues: [JSSubtitleCue] = []
    @State private var externalSubtitleTask: Task<Void, Never>?
    @State private var errorMessage: String?

    @State private var timeObserver: Any?
    @State private var endObserver: NSObjectProtocol?
    @State private var lastSaveWallTime = Date()
    @State private var hideControlsTask: Task<Void, Never>?
    @State private var feedbackTask: Task<Void, Never>?

    private enum DragAxis {
        case none, horizontal, verticalLeft, verticalRight
    }

    init(request: ActivePlaybackRequest) {
        self.request = request
        _currentEpisode = State(initialValue: request.episode)
        _availableStreams = State(initialValue: request.streams)
        _currentStream = State(initialValue: request.streams.first)
    }

    private var currentIndex: Int? {
        request.queue.firstIndex(where: { $0.id == currentEpisode.id })
    }

    private var previousEpisode: EpisodeItem? {
        guard let idx = currentIndex, idx > 0 else { return nil }
        return request.queue[idx - 1]
    }

    private var nextEpisode: EpisodeItem? {
        guard let idx = currentIndex, idx + 1 < request.queue.count else { return nil }
        return request.queue[idx + 1]
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                if let player {
                    AVPlayerSurfaceView(
                        player: player,
                        videoGravity: isZoomedToFill ? .resizeAspectFill : .resizeAspect,
                        onPiPControllerReady: { controller in
                            self.pipController = controller
                        }
                    )
                    .ignoresSafeArea()
                }

                if externalSubtitleID != nil {
                    let caption = externalSubtitleCues.filter { $0.start <= currentTime && currentTime < $0.end }.map(\.text).joined(separator: "\n")
                    if !caption.isEmpty {
                        VStack {
                            Spacer()
                            Text(caption).font(.body.weight(.semibold)).multilineTextAlignment(.center)
                                .foregroundStyle(.white).padding(8).background(.black.opacity(0.75))
                                .padding(.horizontal, 24).padding(.bottom, showControls ? 135 : 28)
                        }.allowsHitTesting(false)
                    }
                }

                // Gesture layer: single tap toggle controls, double-tap left/right seek, swipe gestures, pinch zoom.
                gestureOverlay(size: geo.size)

                // Center feedback pill (seek / zoom).
                if let feedbackText {
                    Text(feedbackText)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.68)))
                        .transition(.opacity)
                }

                // Brightness / Volume pill HUD (Round 5 V7/V8 style).
                if let levelHUD {
                    VStack(spacing: 8) {
                        Image(systemName: levelHUD.icon)
                            .font(.headline)
                            .foregroundStyle(.white)
                        ProgressView(value: Double(levelHUD.value))
                            .tint(.white)
                            .frame(width: 96)
                        Text("\(Int((levelHUD.value * 100).rounded()))%")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.75)))
                }

                // Horizontal scrub target timestamp overlay (Round 5 V3).
                if let scrubPreviewSeconds {
                    VStack {
                        Spacer()
                        Text("\(EpisodeRecognition.formatTime(scrubPreviewSeconds)) / \(EpisodeRecognition.formatTime(duration))")
                            .font(.headline.monospacedDigit().weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.black.opacity(0.76)))
                            .padding(.bottom, 90)
                    }
                }

                if let errorMessage {
                    VStack(spacing: 10) {
                        Text("Playback Error")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Button("Retry") {
                            if let currentStream {
                                loadStream(currentStream, resumeSeconds: currentTime)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MiyomiTheme.accent)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.82)))
                }

                if showControls {
                    controlsOverlay
                        .transition(.opacity)
                }
            }
        }
        .statusBarHidden(!showControls)
        .onAppear {
            configureAudioSession()
            playbackRate = Float(store.preferences.defaultPlaybackSpeed)
            UIApplication.shared.isIdleTimerDisabled = true
            if player == nil, let stream = currentStream {
                let startSec = currentEpisode.watched ? 0 : Double(currentEpisode.positionMs) / 1000.0
                loadStream(stream, resumeSeconds: startSec)
            }
            scheduleHideControls()
        }
        .onDisappear {
            externalSubtitleTask?.cancel()
            saveCurrentProgress()
            player?.pause()
            isPlaying = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .confirmationDialog("Select Stream", isPresented: $showStreamMenu, titleVisibility: .visible) {
            ForEach(availableStreams) { stream in
                Button("\(stream.label) (\(stream.quality))") {
                    currentStream = stream
                    loadStream(stream, resumeSeconds: currentTime)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Playback Speed", isPresented: $showSpeedMenu, titleVisibility: .visible) {
            ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { speed in
                Button("\(speed, specifier: "%.2g")x") {
                    playbackRate = Float(speed)
                    player?.rate = isPlaying ? playbackRate : 0
                    showFeedback("\(String(format: "%.2g", speed))x speed")
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showTracksSheet) {
            TrackSelectionSheet(player: player, externalTracks: currentStream?.subtitles ?? [],
                selectedExternalID: externalSubtitleID, onExternalSelection: selectExternalSubtitle)
        }
    }

    // MARK: - Gesture Overlay

    private func gestureOverlay(size: CGSize) -> some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    seek(by: -Double(store.preferences.rewindSeconds))
                }
                .onTapGesture(count: 1) {
                    toggleControls()
                }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    seek(by: Double(store.preferences.forwardSeconds))
                }
                .onTapGesture(count: 1) {
                    toggleControls()
                }
        }
        .ignoresSafeArea()
        .gesture(
            MagnificationGesture()
                .onEnded { value in
                    if value > 1.15 && !isZoomedToFill {
                        isZoomedToFill = true
                        showFeedback("Zoomed to fill")
                    } else if value < 0.85 && isZoomedToFill {
                        isZoomedToFill = false
                        showFeedback("Original")
                    }
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 16)
                .onChanged { value in
                    if dragAxis == .none {
                        if abs(value.translation.width) > abs(value.translation.height) {
                            dragAxis = .horizontal
                            dragStartTime = currentTime
                        } else {
                            dragAxis = value.startLocation.x < size.width / 2 ? .verticalLeft : .verticalRight
                            gestureStartBrightness = currentScreen()?.brightness ?? 0.5
                            gestureStartVolume = player?.volume ?? 1.0
                        }
                    }

                    switch dragAxis {
                    case .horizontal:
                        let deltaSeconds = Double(value.translation.width / max(size.width, 1)) * 120.0
                        scrubPreviewSeconds = min(max(0, dragStartTime + deltaSeconds), max(duration, 1))
                    case .verticalLeft:
                        let delta = -value.translation.height / max(size.height * 0.65, 1)
                        let target = min(max(0.0, gestureStartBrightness + delta), 1.0)
                        currentScreen()?.brightness = target
                        levelHUD = ("sun.max.fill", Float(target))
                    case .verticalRight:
                        let delta = Float(-value.translation.height / max(size.height * 0.65, 1))
                        let target = min(max(0.0, gestureStartVolume + delta), 1.0)
                        player?.volume = target
                        levelHUD = (target == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", target)
                    case .none:
                        break
                    }
                }
                .onEnded { _ in
                    if dragAxis == .horizontal, let target = scrubPreviewSeconds {
                        seekTo(target)
                    }
                    scrubPreviewSeconds = nil
                    levelHUD = nil
                    dragAxis = .none
                }
        )
    }

    // MARK: - Controls Overlay

    private var controlsOverlay: some View {
        VStack {
            // Top bar
            HStack(spacing: 12) {
                Button {
                    saveCurrentProgress()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(request.media.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(currentEpisode.name)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                }

                Spacer()

                if let pipController, AVPictureInPictureController.isPictureInPictureSupported() {
                    Button {
                        if pipController.isPictureInPictureActive {
                            pipController.stopPictureInPicture()
                        } else {
                            pipController.startPictureInPicture()
                        }
                    } label: {
                        Image(systemName: "pip.enter")
                            .foregroundStyle(.white)
                            .padding(8)
                    }
                }

                Button {
                    isZoomedToFill.toggle()
                    showFeedback(isZoomedToFill ? "Zoomed to fill" : "Original")
                } label: {
                    Image(systemName: isZoomedToFill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .foregroundStyle(.white)
                        .padding(8)
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .background(
                LinearGradient(
                    colors: [Color.black.opacity(0.75), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Spacer()

            // Center transport controls
            HStack(spacing: 38) {
                Button {
                    if let prev = previousEpisode {
                        Task { await switchEpisode(prev) }
                    }
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.title2)
                        .foregroundStyle(previousEpisode == nil ? .white.opacity(0.35) : .white)
                }
                .disabled(previousEpisode == nil)

                Button {
                    seek(by: -Double(store.preferences.rewindSeconds))
                } label: {
                    Image(systemName: "gobackward.5")
                        .font(.title)
                        .foregroundStyle(.white)
                }

                Button {
                    togglePlayPause()
                } label: {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 58))
                        .foregroundStyle(.white)
                }

                Button {
                    seek(by: Double(store.preferences.forwardSeconds))
                } label: {
                    Image(systemName: "goforward.15")
                        .font(.title)
                        .foregroundStyle(.white)
                }

                Button {
                    if let next = nextEpisode {
                        Task { await switchEpisode(next) }
                    }
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.title2)
                        .foregroundStyle(nextEpisode == nil ? .white.opacity(0.35) : .white)
                }
                .disabled(nextEpisode == nil)
            }

            Spacer()

            // Bottom timeline + action buttons
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Text(EpisodeRecognition.formatTime(currentTime))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white)

                    Slider(
                        value: Binding(
                            get: { currentTime },
                            set: { newVal in
                                currentTime = newVal
                                seekTo(newVal)
                            }
                        ),
                        in: 0...max(duration, 1)
                    )
                    .tint(MiyomiTheme.accent)

                    Text(EpisodeRecognition.formatTime(duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white)
                }

                HStack(spacing: 24) {
                    if availableStreams.count > 1 {
                        Button {
                            showStreamMenu = true
                        } label: {
                            Label(currentStream?.quality ?? "Stream", systemImage: "film.stack")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }

                    Button {
                        showTracksSheet = true
                    } label: {
                        Label("CC / Audio", systemImage: "captions.bubble")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }

                    Button {
                        showSpeedMenu = true
                    } label: {
                        Label("\(String(format: "%.2g", playbackRate))x", systemImage: "speedometer")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }

                    Spacer()
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 16)
            .background(
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.8)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    // MARK: - Player Lifecycle

    private func selectExternalSubtitle(_ track: SubtitleTrack?) {
        externalSubtitleTask?.cancel()
        externalSubtitleID = track?.id
        externalSubtitleCues = []
        guard let track, let stream = currentStream else { return }
        externalSubtitleTask = Task { @MainActor in
            do {
                let cues = try await JSSubtitleCue.load(url: track.url, headers: stream.headers)
                guard !Task.isCancelled, externalSubtitleID == track.id, currentStream?.id == stream.id else { return }
                externalSubtitleCues = cues
            } catch {
                guard !Task.isCancelled else { return }
                externalSubtitleID = nil
                showFeedback("Unable to load subtitles: " + error.localizedDescription)
            }
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }

    private func loadStream(_ stream: VideoStream, resumeSeconds: Double) {
        tearDownPlayer()
        externalSubtitleTask?.cancel()
        externalSubtitleID = nil
        externalSubtitleCues = []
        errorMessage = nil

        let asset: AVURLAsset
        if !stream.headers.isEmpty {
            asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": stream.headers])
        } else {
            asset = AVURLAsset(url: stream.url)
        }

        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        self.player = newPlayer

        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak newPlayer] time in
            guard let newPlayer else { return }
            currentTime = time.seconds.isFinite ? max(0, time.seconds) : 0
            if let itemDuration = newPlayer.currentItem?.duration.seconds, itemDuration.isFinite && itemDuration > 0 {
                duration = itemDuration
            }
            if let err = newPlayer.currentItem?.error {
                errorMessage = err.localizedDescription
            }
            if Date().timeIntervalSince(lastSaveWallTime) >= 5.0 {
                saveCurrentProgress()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                isPlaying = false
                saveCurrentProgress(forceComplete: true)
                if store.preferences.autoPlayNextEpisode, let next = nextEpisode {
                    await switchEpisode(next)
                }
            }
        }

        if resumeSeconds > 1 {
            newPlayer.seek(to: CMTime(seconds: resumeSeconds, preferredTimescale: 600))
        }
        newPlayer.play()
        newPlayer.rate = playbackRate
        isPlaying = true
        lastSaveWallTime = Date()
    }

    private func switchEpisode(_ episode: EpisodeItem) async {
        saveCurrentProgress()
        currentEpisode = episode
        if let localPath = episode.localFilePath, FileManager.default.fileExists(atPath: localPath) {
            let local = VideoStream(label: "Offline", url: URL(fileURLWithPath: localPath), quality: "Local", isHLS: false)
            availableStreams = [local]
            currentStream = local
            loadStream(local, resumeSeconds: 0)
            return
        }
        if let ext = store.extensionByPkg(request.media.sourceId),
           let streams = try? await JSExtensionExecutor.fetchVideoStreams(ext: ext, episodeUrl: episode.url),
           let first = streams.first {
            availableStreams = streams
            currentStream = first
            loadStream(first, resumeSeconds: 0)
        } else if let direct = URL(string: episode.url) {
            let stream = VideoStream(label: "Direct", url: direct, quality: "Auto")
            availableStreams = [stream]
            currentStream = stream
            loadStream(stream, resumeSeconds: 0)
        }
    }

    private func tearDownPlayer() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        player?.pause()
        player = nil
        hideControlsTask?.cancel()
    }

    private func saveCurrentProgress(forceComplete: Bool = false) {
        let elapsedMs = Int64(max(0, Date().timeIntervalSince(lastSaveWallTime) * 1000))
        lastSaveWallTime = Date()
        let posMs = forceComplete && duration > 0 ? Int64(duration * 1000) : Int64(currentTime * 1000)
        let durMs = Int64(duration * 1000)
        store.saveVideoProgress(
            episodeId: currentEpisode.id,
            positionMs: posMs,
            durationMs: durMs,
            deltaViewingMs: min(elapsedMs, 15_000)
        )
    }

    private func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
            saveCurrentProgress()
        } else {
            player.play()
            player.rate = playbackRate
            isPlaying = true
            scheduleHideControls()
        }
    }

    private func seek(by delta: Double) {
        let target = min(max(0, currentTime + delta), max(duration, 1))
        seekTo(target)
        let sign = delta >= 0 ? "+" : ""
        showFeedback("\(sign)\(Int(delta))s")
    }

    private func seekTo(_ seconds: Double) {
        currentTime = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func toggleControls() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showControls.toggle()
        }
        if showControls {
            scheduleHideControls()
        }
    }

    private func scheduleHideControls() {
        hideControlsTask?.cancel()
        hideControlsTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, isPlaying else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                showControls = false
            }
        }
    }

    private func showFeedback(_ text: String) {
        feedbackTask?.cancel()
        withAnimation { feedbackText = text }
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            withAnimation { feedbackText = nil }
        }
    }

    private func currentScreen() -> UIScreen? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen
    }
}

private struct TrackSelectionSheet: View {
    let player: AVPlayer?
    let externalTracks: [SubtitleTrack]
    let selectedExternalID: String?
    let onExternalSelection: (SubtitleTrack?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var audioGroup: AVMediaSelectionGroup?
    @State private var subtitleGroup: AVMediaSelectionGroup?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            List {
                if !externalTracks.isEmpty {
                    Section("External Subtitles") {
                        Button("Off") { onExternalSelection(nil); dismiss() }
                        ForEach(externalTracks) { track in
                            Button {
                                if let group = subtitleGroup { player?.currentItem?.select(nil, in: group) }
                                onExternalSelection(track)
                                dismiss()
                            } label: {
                                HStack { Text(track.label); Spacer(); if selectedExternalID == track.id { Image(systemName: "checkmark") } }
                            }
                        }
                    }
                }
                if let item = player?.currentItem {
                    if let audioGroup, !audioGroup.options.isEmpty {
                        trackSection(title: "Audio", allowOff: false, group: audioGroup, item: item)
                    }
                    if let subtitleGroup, !subtitleGroup.options.isEmpty {
                        trackSection(title: "Subtitles", allowOff: true, group: subtitleGroup, item: item)
                    }
                    if loaded && externalTracks.isEmpty && (audioGroup?.options.isEmpty ?? true) && (subtitleGroup?.options.isEmpty ?? true) {
                        Text("No alternate audio or subtitle tracks available.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("No alternate audio or subtitle tracks available.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Audio & Subtitles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                guard let asset = player?.currentItem?.asset else {
                    loaded = true
                    return
                }
                audioGroup = try? await asset.loadMediaSelectionGroup(for: .audible)
                subtitleGroup = try? await asset.loadMediaSelectionGroup(for: .legible)
                loaded = true
            }
        }
    }

    @ViewBuilder
    private func trackSection(
        title: String,
        allowOff: Bool,
        group: AVMediaSelectionGroup,
        item: AVPlayerItem
    ) -> some View {
        let selected = item.currentMediaSelection.selectedMediaOption(in: group)
        Section(title) {
            if allowOff {
                Button {
                    onExternalSelection(nil)
                    item.select(nil, in: group)
                } label: {
                    HStack {
                        Text("Off")
                        Spacer()
                        if selected == nil { Image(systemName: "checkmark") }
                    }
                }
            }
            ForEach(group.options, id: \.displayName) { option in
                Button {
                    if group === subtitleGroup { onExternalSelection(nil) }
                    item.select(option, in: group)
                } label: {
                    HStack {
                        Text(option.displayName)
                        Spacer()
                        if selected == option { Image(systemName: "checkmark") }
                    }
                }
            }
        }
    }
}
