import XCTest
import SwiftUI
@testable import Fieldline
final class QuarterbackTests:XCTestCase {
    static let book=QuarterbackBook(RecencyTests.games)
    func testReplayMatchesResearch(){
        for (years,n,before,after) in [(2023...2025,815,527,539),(2026...2026,228,143,148)] {
            let rows=RecencyTests.bank.rows[.all]!.filter{years.contains($0.game.year) && $0.game.week<=18 && $0.game.final && $0.game.margin != 0}
            let base=Stats(rows,0),tuned=Stats(rows.map{$0.withQB(Self.book.deltas[$0.id])},0)
            XCTAssertEqual(rows.count,n)
            XCTAssertEqual(base.won,before)
            XCTAssertEqual(tuned.won,after)
            XCTAssertLessThan(tuned.error,base.error)
            print("QB",years,base.error/Double(n),tuned.error/Double(n))
        }
    }
    func testNoLeakage(){
        let games=RecencyTests.games,g=games.first{$0.id=="2025_12_CAR_SF"}!
        let earlier=QuarterbackBook(games.filter{$0.day<g.day}+[g])
        XCTAssertEqual(earlier.deltas[g.id],Self.book.deltas[g.id])
    }
    func testOverride()throws{
        let games=RecencyTests.games
        let g=try XCTUnwrap(games.first{!$0.final && $0.homeQB != nil})
        let past=try XCTUnwrap(games.last{$0.final})
        let backup=QuarterbackBook(games,overrides:[g.id+"|"+g.home:QuarterbackBook.unknown,past.id+"|"+past.home:QuarterbackBook.unknown])
        XCTAssertEqual(backup.deltas[g.id]?.homeName,"First-time starter")
        XCTAssertEqual(backup.deltas[g.id]?.away,Self.book.deltas[g.id]?.away)
        XCTAssertNotEqual(backup.deltas[g.id]?.home,Self.book.deltas[g.id]?.home)
        XCTAssertEqual(backup.deltas[past.id],Self.book.deltas[past.id])
        XCTAssertTrue(Self.book.options("SF",since:2025).contains{$0.name=="Brock Purdy"})
    }
    func testComposesAndSaves()throws{
        let f=RecencyTests.bank.find("2026_16_SF_KC",.all)!.adjusted(true)
        let d=QBDelta(away:1,home:-2,awayName:"A",homeName:"B")
        let q=f.withQB(d)
        XCTAssertEqual(q.diff,f.diff-3,accuracy:1e-10)
        XCTAssertEqual(q.sum,f.sum)
        XCTAssertEqual(q.adjusted(false).diff,f.adjusted(false).diff-3,accuracy:1e-10)
        XCTAssertEqual(q.withQB(nil).diff,f.diff,accuracy:1e-10)
        let saved=try JSONEncoder().encode(Entry(f:q,stamp:Date()))
        XCTAssertEqual(try JSONDecoder().decode(Entry.self,from:saved).f.qb,d)
        // Picks saved by 1.7 have no quarterback fields.
        var old=try XCTUnwrap(JSONSerialization.jsonObject(with:saved) as? [String:Any])
        var forecast=try XCTUnwrap(old["f"] as? [String:Any]),game=try XCTUnwrap(forecast["game"] as? [String:Any])
        for key in ["awayQB","homeQB","awayQBName","homeQBName"] {game[key]=nil}
        forecast["qb"]=nil;forecast["game"]=game;old["f"]=forecast
        XCTAssertNil(try JSONDecoder().decode(Entry.self,from:JSONSerialization.data(withJSONObject:old)).f.qb)
    }
    func testGoldUsesQuarterbacks(){
        let bank=RecencyTests.bank,book=Self.book
        let seed=try! JSONDecoder().decode([String:[Double]].self,from:Data(contentsOf:URL(fileURLWithPath:"pressure.json")))
        let trials=PressureDelta.build(bank.rows[.all]!,[:],seed:seed)
        for years in [2023...2025,2026...2026] {
            for mode in Horizon.allCases {
                let rows=bank.rows[mode]!.filter{years.contains($0.game.year) && $0.game.week<=18 && $0.game.final && $0.game.margin != 0}.map{$0.withQB(book.deltas[$0.id])}
                let w=Stats(rows,0),t=Stats(rows.map{$0.withTrial(trials[$0.id])},0)
                print("QB",years,mode.rawValue,w.won,w.rate,w.error/Double(w.n),"with experiment",t.won,t.error/Double(t.n))
                if mode == .all {
                    let picks=rows.filter{bank.goldPick($0,refs:false)},g=Stats(picks,0),raw=Stats(rows,0,0.70)
                    print("QB GOLD",years,g.won,g.n,g.rate,"any 70%",raw.won,raw.n,raw.rate)
                    XCTAssertGreaterThan(Double(g.won)/Double(g.n),0.70)
                }
            }
        }
    }
    func testNewestSchedule(){
        let all=RecencyTests.games,old=Array(all.prefix(7000))
        XCTAssertEqual(Game.newest(old,all).count,all.count)
        XCTAssertEqual(Game.newest(all,old).count,all.count)
        XCTAssertEqual(Game.newest([],old).count,old.count)
    }
    func testCache(){
        let cache=Cache<Int>()
        XCTAssertEqual([cache.get("a"){1},cache.get("a"){2}],[1,1])
        XCTAssertEqual(cache.misses,1)
        cache.clear()
        XCTAssertEqual(cache.get("a"){3},3)
    }
}
extension QuarterbackTests {
    @MainActor func testCardRenders()throws {
        _=NSApplication.shared
        let s=Store()
        let f=try XCTUnwrap(RecencyTests.bank.rows[.all]?.first{!$0.game.final && $0.game.homeQB != nil && $0.game.market != nil}).adjusted(false)
        s.qbs=Self.book
        let q=f.withQB(Self.book.deltas[f.id])
        let page=VStack(spacing:14){
            MatchupCard(f:q,actualScore:nil,highlight:false,printing:true)
            QBView(f:q)
        }.environmentObject(s).padding(24).frame(width:720).fixedSize(horizontal:false,vertical:true).foregroundStyle(.white).background(Color(red:0.065,green:0.079,blue:0.098))
        let data=try DashboardJPEG.encode(page)
        XCTAssertGreaterThan(data.count,5000)
        if let path=ProcessInfo.processInfo.environment["QB_CARD"] {try data.write(to:URL(fileURLWithPath:path))}
    }
}
extension LiveTests {
    func testKickoffMatchesPregame(){
        for diff in [-14.0,-7,0,3,7.08,14] {
            var g=f;g.diff=diff
            let start=LiveEstimate(g,game(1,900,0,0))
            XCTAssertEqual(start.homeWin+start.tied/2,g.win,accuracy:0.01)
            XCTAssertEqual(start.homeWin+start.awayWin+start.tied,1,accuracy:1e-6)
        }
        XCTAssertEqual(LiveEstimate.additional(11,0.5),LiveEstimate.distribution(11))
    }
}
