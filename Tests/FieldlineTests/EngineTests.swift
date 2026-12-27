import XCTest
@testable import Fieldline
final class EngineTests:XCTestCase {
    let games = Game.parse(try! String(contentsOfFile:"games.csv",encoding:.utf8))
    func testSnapshot(){
        XCTAssertEqual(games.count,7548)
        XCTAssertTrue(games.last!.a == nil)
        let board = replay(games)
        for y in [2023,2024,2025,2026] {
            let year = board.filter{$0.game.year==y && $0.game.final}
            let paired = year.filter{$0.market != nil && $0.market != 0.5 && $0.win != 0.5}
            print("REPORT",y,year.count,(0..<3).map{Stats(year,$0).rate},Stats(paired,0).rate,Stats(paired,3).rate)
        }
        XCTAssertEqual(board.filter{$0.game.year==2025}.count,285)
    }
    func testPriorOnly(){
        let x = replay(Array(games.prefix(200)))
        let y = replay(games)
        XCTAssertEqual(x.map{$0.win},Array(y.prefix(200)).map{$0.win})
        XCTAssertEqual(x[0].diff,1.9,accuracy:0.0001)
        let f = x.first{$0.id=="1999_01_MIN_ATL"}!
        XCTAssertTrue(x.prefix(14).allSatisfy{abs($0.diff-1.9)<0.0001 && $0.sum==43})
        XCTAssertEqual(f.game.spread,-4)
        XCTAssertGreaterThan(f.cover!,0.5)
        XCTAssertEqual(grade(f,f.game,1),"Win")
        XCTAssertEqual(grade(f,f.game,0),"Loss")
        XCTAssertEqual(grade(f,f.game,2),"Win")
    }
    func testSim(){
        let f = replay(games).last!
        let sim = Simulation(f)
        XCTAssertEqual(sim.bins.reduce(0,+),100000)
        XCTAssertEqual(sim.bins,Simulation(f).bins)
        XCTAssertNil(f.cover)
        XCTAssertNil(f.over)
    }
    func testPush()throws{
        let f = replay(games).first{$0.game.final && $0.game.points==$0.game.total}!
        XCTAssertEqual(Stats([f],2).pushes,1)
        XCTAssertEqual(Stats([f],2).n,0)
        let snapshot = Entry(f:f,stamp:Date())
        let decoded = try JSONDecoder().decode(Entry.self,from:JSONEncoder().encode(snapshot))
        XCTAssertEqual(decoded.f.game.total,f.game.total)
        XCTAssertEqual(decoded.f.win,f.win)
    }
}
extension EngineTests {
    func testReferee() {
        let board = replay(games)
        for year in [2016,2025,2026] {
            let list = board.filter{(year==2016 ? $0.game.year>=year : $0.game.year==year) && $0.game.final && $0.offset != 0}
            for flag in [false,true] {
                let a = list.map{$0.adjusted(flag)}
                let w = Stats(a,0)
                print("REF",year,flag,list.count,w.won,w.lost,w.error/Double(w.n),Stats(a,1).rate)
            }
        }
        let f = board.first{$0.id=="2026_16_SF_KC"}!
        print("TORBERT",f.record!,f.win,f.adjusted(true).win,f.offset)
        XCTAssertEqual(f.game.referee,"Ron Torbert")
        XCTAssertNotEqual(f.adjusted(true).diff,f.diff)
        XCTAssertEqual(f.adjusted(true).adjusted(false).diff,f.diff)
        XCTAssertEqual(f.adjusted(true).sum,f.sum)
        XCTAssertTrue(board.filter{$0.game.neutral || $0.game.referee==nil || ($0.record?.count ?? 0)<20}.allSatisfy{$0.offset==0})
    }
}
