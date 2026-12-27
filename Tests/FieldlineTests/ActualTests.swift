import XCTest
@testable import Fieldline
final class ActualTests:XCTestCase {
    let f = replay(Game.parse(try! String(contentsOfFile:"games.csv",encoding:.utf8))).first{$0.id=="2026_16_SF_KC"}!
    let live = LiveGame(away:7,home:3,quarter:2,seconds:10,state:"in",detail:"",possession:nil,situation:"",checked:Date())
    let json = """
    {"scoringPlays":[
    {"id":"2","team":{"abbreviation":"SF"},"clock":{"displayValue":"8:05"},"period":{"number":2},"type":{"text":"Passing Touchdown"},"text":"Christian McCaffrey 4 Yd pass from Brock Purdy (PAT)"},
    {"id":"1","team":{"abbreviation":"KC"},"clock":{"displayValue":"9:33"},"period":{"number":1},"type":{"abbreviation":"FG"},"text":"Justin Tucker 32 Yd Field Goal"},
    {"id":"1","team":{"abbreviation":"KC"},"clock":{"displayValue":"9:33"},"period":{"number":1},"type":{"abbreviation":"FG"},"text":"Justin Tucker 32 Yd Field Goal"}]}
    """
    func testActualPlays()throws {
        let events = try ActualFeed.parse(Data(json.utf8),live,f.game)
        XCTAssertEqual(events.map{$0.slot},[1,4])
        XCTAssertEqual(events.map{$0.player},["Justin Tucker","Christian McCaffrey"])
        let c = Candidate(team:"SF",name:"C.McCaffrey",kind:"TD",first:0,firstTD:0,rate:0,weights:[],plays:1,red:1,scores:1)
        XCTAssertTrue(events[1].matches(c))
        XCTAssertFalse(events[0].matches(c))
    }
    func testMismatchedFeed(){
        for wrong in [json.replacingOccurrences(of:"SF",with:"MIN"),json.replacingOccurrences(of:"8:05",with:"0:03"),"{\"scoringPlays\":[]}"] {
            XCTAssertThrowsError(try ActualFeed.parse(Data(wrong.utf8),live,f.game))
        }
    }
}
