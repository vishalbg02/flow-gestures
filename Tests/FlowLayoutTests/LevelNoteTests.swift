import XCTest
@testable import Flow

final class LevelNoteTests:XCTestCase {
    func testExplicitReadingWinsOverTheMessage() {
        // While an output settles the text is a status, not a level.
        let note = LevelNote("Checking output…",icon:"hourglass",level:.init(kind:.volume,value:0.504))
        XCTAssertEqual(note.reading?.percent,50)
        XCTAssertEqual(note.title,"Volume")
        XCTAssertEqual(note.message,"Checking output…")
        XCTAssertFalse(note.warning || note.preview)
    }

    func testTextAloneStillShowsTheSettingsPreview() {
        let live = LevelNote("Brightness 68%",icon:"sun.max.fill"), lift = LevelNote("Brightness 68% on lift",icon:"sun.max.fill")
        for note in [live,lift] {
            XCTAssertEqual(note.reading,LevelReading(kind:.brightness,value:0.68))
            XCTAssertEqual(note.size.height,LevelNote.height)
        }
        XCTAssertFalse(live.preview)
        XCTAssertTrue(lift.preview)
        XCTAssertEqual(LevelNote("Muted • 50%",icon:"speaker.slash").reading?.muted,true)
        for text in ["Notes 101%","Battery 40%","Brightness %"] { XCTAssertNil(LevelNote(text,icon:"info.circle").reading) }
        XCTAssertNil(LevelNote("Brightness 140%",icon:"sun.max.fill").reading)
    }

    func testProblemsNeverLookLikeALevel() {
        let note = LevelNote("Output changed. Try again.",icon:"exclamationmark.triangle")
        XCTAssertNil(note.reading)
        XCTAssertTrue(note.warning)
        XCTAssertEqual(note.title,"Output changed")
        XCTAssertEqual(note.detail,"Try again.")
        XCTAssertLessThanOrEqual(note.size.width,LevelNote.width)
        XCTAssertNil(LevelNote("No active audio output.",icon:"exclamationmark.triangle").detail)
    }

    func testLimitsFollowTheDevice() {
        XCTAssertEqual(LevelReading(kind:.brightness,value:0.05).limit,"Min")
        XCTAssertNil(LevelReading(kind:.volume,value:0.05).limit)
        XCTAssertEqual(LevelReading(kind:.volume,value:0).limit,"Min")
        XCTAssertEqual(LevelReading(kind:.keylight,value:1).limit,"Max")
        XCTAssertNil(LevelReading(kind:.volume,value:0,muted:true).limit)
    }
}
