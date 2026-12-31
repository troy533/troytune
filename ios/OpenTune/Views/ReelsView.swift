import OpenTuneCore
import SwiftUI

/**
 * Reels: one song at a time, full screen, with a large cover and a button to
 * save it for offline listening. Swipe up for the next song, down for the
 * previous one; the next song starts by itself when one ends.
 *
 * The songs come from what the app already has: recently played songs first,
 * then YouTube Music's home feed and the radio of the first song (songs like
 * it), and a genre search if there is nothing else. Saved songs work without
 * the internet. Downloads use the app's own download engine (see Library).
 */
struct ReelsView: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    @State private var loading = false
    @State private var started = false
    @State private var error: String?
    @State private var dragY: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.background.ignoresSafeArea()
                if let song = player.current {
                    ReelPage(song: song)
                        .id(song.videoId)
                        .offset(y: dragY)
                        .opacity(1 - min(abs(dragY) / max(geo.size.height, 1), 0.35))
                        .gesture(verticalSwipe())
                } else if loading {
                    ProgressView().controlSize(.large)
                } else if let error {
                    ErrorState(message: error) { Task { await loadFeed() } }
                } else {
                    EmptyNote(icon: "play.rectangle", title: "No songs yet",
                              message: "Tap Try Again, or play a song from Home or Search.")
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Theme.background)
        .ignoresSafeArea(edges: .top)
        .accessibilityIdentifier("reels")
        .task {
            guard !started else { return }
            started = true
            if player.queue.isEmpty {
                await loadFeed()
            } else if !player.isPlaying, player.error == nil, player.current != nil {
                // A song is loaded but paused: it plays as soon as the screen opens.
                player.toggle()
            }
        }
    }

    /** Swipe up for the next song, down for the previous one. */
    private func verticalSwipe() -> some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                let dy = value.translation.height
                // A little resistance at the ends of the feed.
                let atEnd = dy < 0 && player.index + 1 >= player.queue.count
                let atStart = dy > 0 && player.index <= 0
                dragY = (atEnd || atStart) ? dy * 0.25 : dy
            }
            .onEnded { value in
                let dy = value.translation.height
                let predicted = value.predictedEndTranslation.height
                withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) { dragY = 0 }
                if dy < -60 || (dy < -20 && predicted < -160) {
                    goNext()
                } else if dy > 60 || (dy > 20 && predicted > 160) {
                    goPrevious()
                }
            }
    }

    private func goNext() {
        if player.index + 1 < player.queue.count {
            withAnimation(.easeOut(duration: 0.2)) { player.jump(to: player.index + 1) }
        } else if player.autoplay {
            // The queue ran out: the player brings more songs like the last one.
            player.next()
        }
    }

    private func goPrevious() {
        if player.index > 0 {
            withAnimation(.easeOut(duration: 0.2)) { player.jump(to: player.index - 1) }
        }
    }

    /** Builds the feed from what the app has, then starts the first song at once. */
    @MainActor
    private func loadFeed() async {
        loading = true
        error = nil
        defer { loading = false }

        var songs: [Song] = []
        var seen = Set<String>()
        func add(_ new: [Song]) {
            for song in new where !song.videoId.isEmpty && seen.insert(song.videoId).inserted {
                songs.append(song)
            }
        }

        // Recently played first: it works without the network too.
        add(library.recent)

        // The songs of YouTube Music's home feed.
        if songs.count < 10, let page = try? await MusicRepository.home() {
            add(page.shelves.flatMap { $0.items }.compactMap(\.song))
        }

        // Songs like the first one (YouTube Music's radio).
        if let seed = songs.first {
            add((try? await MusicRepository.radio(after: seed)) ?? [])
        }

        // A genre search as the last way to fill the feed.
        if songs.count < 5 {
            for query in ["top songs", "pop hits", "rock classics"] {
                if Task.isCancelled { break }
                let found = ((try? await MusicRepository.searchSongs(query)) ?? []).compactMap { result -> Song? in
                    switch result {
                    case let .topTrack(song), let .track(song): return song
                    case .browse: return nil
                    }
                }
                add(found)
                if songs.count >= 20 { break }
            }
        }

        // Saved songs play without the internet.
        add(library.downloads.map(\.song))

        if Task.isCancelled {
            started = false
            return
        }

        guard !songs.isEmpty else {
            error = "No songs yet. Check your connection, then try again."
            started = false
            return
        }
        player.play(Array(songs.prefix(40)), from: 0)
    }
}

/** One song of the reels: a large cover, its title and artist, play and download. */
private struct ReelPage: View {
    @EnvironmentObject private var player: Player
    @EnvironmentObject private var library: Library
    let song: Song

    var body: some View {
        PaletteReader(url: song.thumbnailUrl) { colors in
            ZStack {
                CoverBackdrop(colors: colors, artworkUrl: song.thumbnailUrl, moving: player.isPlaying)
                GeometryReader { geo in
                    let side = min(geo.size.width - 44, geo.size.height * 0.44)
                    VStack(spacing: 14) {
                        Spacer(minLength: 16)
                        Artwork(url: song.thumbnailUrl, size: Art.player, corner: 18)
                            .frame(width: side, height: side)
                            .shadow(color: .black.opacity(0.38), radius: 24, y: 12)
                            .scaleEffect(player.isPlaying ? 1 : 0.94)
                            .animation(.spring(response: 0.45, dampingFraction: 0.78), value: player.isPlaying)
                            .accessibilityLabel("Cover of \(song.title)")
                        VStack(spacing: 4) {
                            Text(song.title)
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                            HStack(spacing: 5) {
                                if song.isExplicit == true { ExplicitBadge() }
                                Text(song.artist)
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 24)
                        Spacer(minLength: 6)
                        controls
                        Spacer(minLength: 10)
                        Text("Swipe up for the next song · Swipe down for the previous")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 10)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 16) {
            playButton
            downloadButton
        }
        .padding(.horizontal, 24)
    }

    private var playButton: some View {
        Button { player.toggle() } label: {
            ZStack {
                Circle().fill(.white.opacity(0.16))
                Circle().stroke(.white.opacity(0.18), lineWidth: 0.5)
                if player.isBuffering && !player.isPlaying {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                        .contentTransitionSymbol()
                }
            }
            .frame(width: 68, height: 68)
            .contentShape(Circle())
        }
        .buttonStyle(.pressable(0.9))
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }

    @ViewBuilder private var downloadButton: some View {
        if library.isDownloaded(song) {
            HStack(spacing: 7) {
                Image(systemName: "arrow.down.circle.fill")
                Text("Downloaded")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.white.opacity(0.14), in: Capsule())
            .accessibilityLabel("Downloaded")
        } else if let fraction = library.downloading[song.videoId] {
            Button { library.cancelDownload(song.videoId) } label: {
                HStack(spacing: 8) {
                    ZStack {
                        Circle().stroke(.white.opacity(0.25), lineWidth: 2.5)
                        Circle()
                            .trim(from: 0, to: max(0.03, fraction))
                            .stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 0.3), value: fraction)
                    }
                    .frame(width: 18, height: 18)
                    Text("Downloading \(Int(fraction * 100))%")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.white.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.pressable(0.94))
            .accessibilityLabel("Downloading, \(Int(fraction * 100)) percent. Tap to stop.")
        } else {
            Button { library.download(song) } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.down.circle")
                    Text("Download")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(.white.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.pressable(0.94))
            .accessibilityLabel("Download")
        }
    }
}
