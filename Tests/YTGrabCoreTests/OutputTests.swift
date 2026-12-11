// No Foundation here: with the Command Line Tools, importing it next to Testing fails
// to find the _Testing_Foundation overlay.
import Testing
@testable import YTGrabCore

@Test func parsesTheLinesTheAppShows() {
    #expect(OutputLine("File: /Volumes/USB/My song.mp3") == .file("/Volumes/USB/My song.mp3"))
    #expect(OutputLine("ERROR: [youtube] abc-123_xyz: Video unavailable") == .error("Video unavailable"))
    #expect(OutputLine("ERROR: can't write to /Volumes/USB - is the drive plugged in?")
        == .error("can't write to /Volumes/USB - is the drive plugged in?"))
    #expect(OutputLine("[download] Destination: /tmp/ytgrab/Trip to Baku.f137.mp4") == .started(title: "Trip to Baku"))
    #expect(OutputLine("[download]  42.5% of    3.12MiB at  1.20MiB/s ETA 00:02") == .progress(0.425))
    #expect(OutputLine("[ExtractAudio] Destination: /tmp/ytgrab/Song.mp3") == .converting)
    #expect(OutputLine("[Merger] Merging formats into \"/tmp/ytgrab/Clip.mp4\"") == .merging)
    #expect(OutputLine("--- sign-in needed, retrying with Chrome cookies") == .retryingWithSignIn)
    #expect(OutputLine("[youtube] abc: Downloading webpage") == .other)
}

@Test func parsesPlaylistsAndSkippedVideos() {
    #expect(OutputLine("Already on the drive: /Volumes/USB/ofis/Song.mp3") == .alreadyThere("/Volumes/USB/ofis/Song.mp3"))
    #expect(OutputLine("[download] Downloading playlist: Road trip") == .playlist(title: "Road trip"))
    #expect(OutputLine("[download] Downloading item 3 of 12") == .item(3, of: 12))
    #expect(OutputLine("[download] Downloading video 3 of 12") == .item(3, of: 12))
    #expect(OutputLine("Playlist: 9 downloaded, 2 already on the drive, 1 failed")
        == .playlistDone(downloaded: 9, alreadyThere: 2, failed: 1))
    #expect(OutputLine("[download] 01 - Song has already been recorded in the archive") == .other)
}

@Test func splitsOnCarriageReturnsAndNewlines() {
    let splitter = LineSplitter()
    #expect(splitter.feed(Array("[download]  10%\r[download]  20%\rhalf".utf8)) == ["[download]  10%", "[download]  20%"])
    #expect(splitter.feed(Array(" line\n".utf8)) == ["half line"])
}

@Test func keepsCyrillicSplitBetweenReads() {
    let bytes = Array("File: Привет.mp3\n".utf8)
    let splitter = LineSplitter()
    // Cut in the middle of the two-byte "П".
    #expect(splitter.feed(Array(bytes[..<7])).isEmpty)
    #expect(splitter.feed(Array(bytes[7...])) == ["File: Привет.mp3"])
}
