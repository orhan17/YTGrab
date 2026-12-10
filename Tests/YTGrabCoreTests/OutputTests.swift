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

@Test func parsesDriveCleaning() {
    #expect(OutputLine("CLEANED 37 1184 120 120") == .cleaned(files: 37, freedKB: 1184, tracksBefore: 120, tracksAfter: 120))
    #expect(OutputLine("CLEANED 37 oops") == .other)
    #expect(OutputLine("EJECTED") == .ejected)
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
