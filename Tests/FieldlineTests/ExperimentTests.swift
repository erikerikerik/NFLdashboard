import XCTest
@testable import Fieldline
final class ExperimentTests:XCTestCase {
    let bank=RecencyTests.bank
    let seed=try! JSONDecoder().decode([String:[Double]].self,from:Data(contentsOf:URL(fileURLWithPath:"pressure.json")))
    func testResearchParity(){
        let rows=bank.rows[.all]!
        let model=PressureDelta.build(rows,[:],seed:seed)
        for (years,n,before,after) in [(2023...2025,815,527,529),(2026...2026,228,143,146)]{
            let games=rows.filter{years.contains($0.game.year) && $0.game.week<=18 && $0.game.final && $0.game.margin != 0}
            XCTAssertEqual(games.count,n)
            XCTAssertEqual(games.compactMap{model[$0.id]}.count,n)
            let adjusted=games.map{$0.withTrial(model[$0.id])}
            XCTAssertEqual(Stats(games,0).won,before)
            XCTAssertEqual(Stats(adjusted,0).won,after)
            print("EXPERIMENT",years,Stats(adjusted,0).won,Stats(adjusted,0).rate)
        }
    }
    func testNoLeakage()throws{
        let rows=bank.rows[.all]!,id="2026_16_SF_KC"
        let current=PressureDelta.build(rows,[:],seed:seed)
        let earlier=PressureDelta.build(rows,[:],seed:seed.filter{!$0.key.hasPrefix(id)})
        XCTAssertEqual(try XCTUnwrap(current[id]).points,try XCTUnwrap(earlier[id]).points)
        XCTAssertNil(PressureDelta.build(rows,[:],seed:[:])[id])
    }
    func testOffAndSaved()throws{
        let f=try XCTUnwrap(bank.find("2026_16_SF_KC",.all)).adjusted(true)
        let d=PressureDelta(frequency:0.3,cost:0.2)
        let trial=f.withTrial(d)
        XCTAssertEqual(f.diff+0.5,trial.diff,accuracy:1e-10)
        XCTAssertEqual(trial.sum,f.sum)
        XCTAssertEqual(trial.withTrial(nil).win,f.win,accuracy:1e-10)
        XCTAssertEqual(trial.adjusted(false).diff,f.adjusted(false).diff+0.5,accuracy:1e-10)
        let saved=try JSONEncoder().encode(Entry(f:trial,stamp:Date()))
        XCTAssertEqual(try JSONDecoder().decode(Entry.self,from:saved).f.trial?.points,0.5)
        let weak=try XCTUnwrap(bank.rows[.all]?.first{bank.goldPick($0,refs:false)})
        var base=weak;base.diff=0
        XCTAssertFalse(bank.goldPick(base.withTrial(PressureDelta(frequency:weak.diff,cost:0)),refs:false))
    }
    func testPressureImport()throws{
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:file)}
        let csv="""
        game_id,posteam,qtr,quarter_seconds_remaining,td_team,td_player_name,touchdown,field_goal_result,kicker_player_name,play_type,rusher_player_name,receiver_player_name,yardline_100,two_point_attempt,safety,defteam,epa,qb_hit,sack
        G,SF,1,367,SF,A.Test,1,,,pass,,A.Test,12,0,0,KC,1.2,0,0
        G,SF,2,100,,,0,,,pass,,,14,0,0,KC,-2.3,1,1
        """
        try csv.write(to:file,atomically:true,encoding:.utf8)
        XCTAssertEqual(try PlayData.parse(file)["G"]?.pressure?["SF"],[2,1,-2.3])
    }
}
