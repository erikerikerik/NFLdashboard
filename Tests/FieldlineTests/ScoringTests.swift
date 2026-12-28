import XCTest
@testable import Fieldline
final class ScoringTests:XCTestCase {
    let data = try! JSONDecoder().decode(PlayArchive.self,from:Data(contentsOf:URL(fileURLWithPath:"plays.json")))
    let schedule = replay(Game.parse(try! String(contentsOfFile:"games.csv",encoding:.utf8)))
    func testModel()throws {
        let f = schedule.first{$0.id=="2026_16_SF_KC"}!
        let m = try XCTUnwrap(ScoreModel(f,schedule,data,omit:["SF D.Samuel","SF M.Evans"]))
        XCTAssertFalse(m.rows.contains{$0.name=="D.Samuel" || $0.name=="M.Evans"})
        XCTAssertEqual(m.firstBins.reduce(0,+)+m.noScore,1,accuracy:1e-8)
        XCTAssertLessThanOrEqual(m.rows.reduce(0){$0+$1.first},1)
        XCTAssertTrue(m.rows.allSatisfy{$0.inSlot($0.peak)<=$0.anytime})
        XCTAssertEqual(ScorePlay(team:"KC",kind:"FG",player:"K",elapsed:900).clock,"Q1  0:00")
        print("PREVIEW",m.firstBins,m.rows.prefix(6).map{($0.id,pct($0.first),pct($0.firstTD),pct($0.anytime),$0.peak,pct($0.inSlot($0.peak)))})
    }
    func testReplay() throws {
        var n=0,teams=0,first=0,firstTD=0,any=0,time=0,favorite=0
        for f in schedule where f.game.year==2026 && f.game.final {
            let events = try XCTUnwrap(data[f.id]).events
            let m = try XCTUnwrap(ScoreModel(f,schedule,data))
            let a = try XCTUnwrap(m.top),b = try XCTUnwrap(m.topTD),c = try XCTUnwrap(m.lead)
            n+=1
            if events.first?.team == (f.home>f.away ? f.game.home : f.game.away) {teams+=1}
            if events.first?.team == ((f.game.spread ?? 0)>0 ? f.game.home : f.game.away) {favorite+=1}
            if events.first?.slot==m.firstWindow {time+=1}
            if events.first?.player==a.name && events.first?.team==a.team && events.first?.kind==a.kind {first+=1}
            if let t=events.first(where:{$0.kind=="TD"}),t.team==b.team,t.player==b.name {firstTD+=1}
            if events.contains(where:{$0.kind=="TD" && $0.team==c.team && $0.player==c.name}) {any+=1}
        }
        XCTAssertEqual(n,230)
        let audit = ScoringAudit.run(schedule,data,year:2026)
        XCTAssertEqual([audit.games,audit.team,audit.first,audit.firstTD,audit.anytime,audit.window],[230,126,47,35,106,96])
        print("REPLAY",n,teams,first,firstTD,any,time,favorite)
    }
}
extension ScoringTests {
    func testNoLookaheadAndExclusions() throws {
        let f = try XCTUnwrap(schedule.first{$0.id=="2026_15_NE_KC"})
        let a = try XCTUnwrap(ScoreModel(f,schedule,data))
        let before = schedule.filter{$0.game.day<f.game.day}
        let b = try XCTUnwrap(ScoreModel(f,before,data))
        XCTAssertEqual(a.firstBins,b.firstBins)
        XCTAssertEqual(a.top?.id,b.top?.id)
        let player = try XCTUnwrap(a.lead)
        let c = try XCTUnwrap(ScoreModel(f,schedule,data,omit:[player.team+" "+player.name]))
        XCTAssertFalse(c.rows.contains{$0.id==player.id})
        let original = Entry(f:f,stamp:Date(),scoring:a)
        let copy = try JSONDecoder().decode(Entry.self,from:JSONEncoder().encode(original))
        XCTAssertEqual(copy.scoring?.firstWindow,a.firstWindow)
        XCTAssertEqual(copy.scoring?.lead?.name,a.lead?.name)
    }
    func testImport()throws{
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:file)}
        let csv = """
        game_id,posteam,qtr,quarter_seconds_remaining,td_team,td_player_name,touchdown,field_goal_result,kicker_player_name,play_type,rusher_player_name,receiver_player_name,yardline_100,two_point_attempt,safety,defteam,desc
        G,SF,1,367,SF,A.Test,1,,,rush,A.Test,,12,0,0,KC,"a, b"
        G,KC,2,0,,,0,made,B.Test,field_goal,,,18,0,0,SF,test
        G,SF,4,20,SF,C.Test,1,,,no_play,C.Test,,12,0,0,KC,test
        G,KC,5,543,,,0,made,B.Test,field_goal,,,22,0,0,SF,test
        """
        try csv.write(to:file,atomically:true,encoding:.utf8)
        let box = try XCTUnwrap(PlayData.parse(file)["G"])
        XCTAssertEqual(box.events.map{$0.kind},["TD","FG"])
        XCTAssertEqual(box.events.last?.slot,5)
        XCTAssertEqual(box.usage["SF"]?["A.Test"]?.red,1)
    }
}
