import Testing
@testable import YTGrabCore

@Test func findsOneLinkPerLine() {
    let text = """
    https://www.youtube.com/watch?v=aaaaaaaaaaa
    https://www.youtube.com/watch?v=bbbbbbbbbbb
    """
    #expect(Links.extract(from: text) == [
        "https://www.youtube.com/watch?v=aaaaaaaaaaa",
        "https://www.youtube.com/watch?v=bbbbbbbbbbb",
    ])
}

@Test func findsLinksInsideOtherTextAndGluedTogether() {
    let text = "first: https://youtu.be/aaaaaaaaaaa, then https://youtu.be/bbbbbbbbbbbhttps://youtu.be/ccccccccccc"
    #expect(Links.extract(from: text).count == 3)
}

@Test func countsTheSameVideoOnce() {
    let text = """
    https://www.youtube.com/watch?v=aaaaaaaaaaa&list=RDaaaaaaaaaaa&index=2
    https://youtu.be/aaaaaaaaaaa?si=share
    https://m.youtube.com/shorts/aaaaaaaaaaa
    https://music.youtube.com/watch?feature=share&v=aaaaaaaaaaa
    """
    #expect(Links.extract(from: text) == ["https://www.youtube.com/watch?v=aaaaaaaaaaa"])
}

@Test func keepsPlaylistLinks() {
    let playlist = "https://www.youtube.com/playlist?list=PL1234567890"
    #expect(Links.extract(from: playlist) == [playlist])
    #expect(Links.extract(from: "https://music.youtube.com/playlist?list=PL1234567890&si=share") == [playlist])
    #expect(Links.isPlaylist(playlist))
    // A video opened from a playlist is still one video.
    #expect(!Links.isPlaylist(Links.canonical("https://www.youtube.com/watch?v=aaaaaaaaaaa&list=PL1234567890")))
}

@Test func ignoresOtherSites() {
    #expect(Links.extract(from: "https://vimeo.com/123 and https://example.com/youtube.com").isEmpty)
}
