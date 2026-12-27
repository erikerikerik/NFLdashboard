import XCTest
@testable import Fieldline
final class LiveTests:XCTestCase {
    let f = replay(Game.parse(try! String(contentsOfFile:"games.csv",encoding:.utf8))).first{$0.id=="2026_16_SF_KC"}!
    func game(_ q:Int,_ sec:Int,_ a:Int,_ h:Int)->LiveGame {
        LiveGame(away:a,home:h,quarter:q,seconds:sec,state:"in",detail:"",possession:nil,situation:"",checked:Date())
    }
    func testClockAndScore(){
        let before = LiveEstimate(f,game(1,900,0,0))
        XCTAssertEqual(before.projectedHome,f.home,accuracy:1e-6)
        let half = LiveEstimate(f,game(2,0,17,10))
        let late = LiveEstimate(f,game(4,20,17,10))
        XCTAssertGreaterThan(late.awayWin,half.awayWin)
        XCTAssertGreaterThan(late.noMore,half.noMore)
        XCTAssertEqual(half.homeWin+half.awayWin+half.tied,1,accuracy:1e-7)
        XCTAssertEqual(half.homeNext+half.awayNext+half.noMore,1,accuracy:1e-7)
        XCTAssertEqual(LiveEstimate(f,game(3,840,28,26)).over,1,accuracy:1e-7)
        XCTAssertFalse(game(5,600,20,20).canProject)
        XCTAssertFalse(game(4,0,20,20).canProject)
        XCTAssertEqual(LiveEstimate(f,game(4,0,20,20)).tied,1)
    }
    func testMatchingAndMissingClock()throws {
        let json = """
        {"events":[{"status":{"type":{"state":"in","shortDetail":"Q2"},"clock":120,"period":2},"competitions":[{"competitors":[{"id":"1","homeAway":"home","team":{"abbreviation":"KC"},"score":"14"},{"id":"2","homeAway":"away","team":{"abbreviation":"SF"},"score":"10"}],"situation":{"possession":"2"}}]}]}
        """
        let l = try LiveGame.parse(Data(json.utf8),f.game)
        XCTAssertEqual(l.remaining,1920)
        XCTAssertEqual(l.home,14)
        XCTAssertEqual(l.possession,"SF")
        XCTAssertThrowsError(try LiveGame.parse(Data(json.replacingOccurrences(of:"clock",with:"missing").utf8),f.game))
        XCTAssertThrowsError(try LiveGame.parse(Data(json.replacingOccurrences(of:"KC",with:"DET").utf8),f.game))
    }
}
