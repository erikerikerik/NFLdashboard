import XCTest
import SwiftUI
@testable import Fieldline
final class RecencyTests:XCTestCase {
    static let games=Game.parse(try! String(contentsOfFile:"games.csv",encoding:.utf8))
    static let bank=ForecastBank(games)
    func testBands(){
        let w=Horizon.weights(ages:Array(0...9))
        XCTAssertEqual(w[0]!,0.4,accuracy:1e-12)
        XCTAssertEqual(w[1]!,0.25,accuracy:1e-12)
        XCTAssertEqual(w[2]!,0.15,accuracy:1e-12)
        XCTAssertEqual(w[3]!,0.04,accuracy:1e-12)
        XCTAssertEqual(w[9]!,0.02,accuracy:1e-12)
        XCTAssertEqual(Horizon.weights(ages:[1])[1],1)
    }
    func testNoLeakage(){
        let games=Self.games
        let g=games.first{$0.id=="2025_12_CAR_SF"} ?? games[7000]
        let earlier=ForecastBank(games.filter{$0.day<g.day}+[g])
        for mode in Horizon.allCases {
            let a=Self.bank.find(g.id,mode)!,b=earlier.find(g.id,mode)!
            XCTAssertEqual(a.win,b.win,accuracy:1e-10)
            XCTAssertEqual(a.sum,b.sum,accuracy:1e-10)
        }
    }
    func testWindow(){
        let id="2026_16_SF_KC"
        for mode in Horizon.allCases where mode != .adaptive {
            let expected=replay(Self.games.filter{$0.year>=mode.start(2026)}).first{$0.id==id}!
            let f=Self.bank.find(id,mode)!
            XCTAssertEqual(f.diff,expected.diff)
            XCTAssertEqual(f.record?.count,expected.record?.count)
        }
    }
    func testReplay(){
        for mode in Horizon.allCases {
            let rows=Self.bank.rows[mode]!
            XCTAssertEqual(rows.map{$0.id},Self.games.map{$0.id})
            let subset=rows.filter{(2023...2025).contains($0.game.year) && $0.game.week<=18}
            XCTAssertEqual(subset.count,816)
            let w=Stats(subset,0)
            print("AUDIT",mode.rawValue,w.n,w.rate,w.error/Double(w.n),Stats(subset,1).rate,Stats(subset,2).rate)
        }
    }
}
