import XCTest
import SwiftUI
@testable import Fieldline
final class GoldTests:XCTestCase {
    func testGold(){
        let bank=RecencyTests.bank
        for range in [2023...2025,2026...2026,2023...2023,2024...2024,2025...2025] {
            let games=bank.rows[.all]!.filter{range.contains($0.game.year) && $0.game.final && $0.game.margin != 0 && $0.game.week<=18}
            let subset=games.filter{bank.goldPick($0,refs:false)}
            let raw=games.filter{max($0.win,1-$0.win)>=0.70}
            print("GOLD",range,games.count,subset.count,Stats(subset,0).won,Stats(subset,0).rate,raw.count,Stats(raw,0).won,Stats(raw,0).rate)
            XCTAssertFalse(subset.isEmpty)
            for g in subset {
                XCTAssertGreaterThanOrEqual(max(g.win,1-g.win),0.70)
                XCTAssertEqual(g.pick(0),bank.find(g.id,.adaptive)?.pick(0))
                XCTAssertEqual(g.pick(0),bank.find(g.id,.three)?.pick(0))
                var reversed=g;reversed.diff = -g.diff
                XCTAssertFalse(bank.goldPick(reversed,refs:false))
            }
        }
    }
}
extension GoldTests {
    @MainActor func testStaticGold() throws {
        _=NSApplication.shared
        let bank=RecencyTests.bank
        let f=try XCTUnwrap(bank.rows[.all]?.last{bank.goldPick($0,refs:false) && $0.game.year==2026})
        let card=MatchupCard(f:f,actualScore:nil,highlight:true,printing:true).padding(24).frame(width:540).fixedSize(horizontal:false,vertical:true).foregroundStyle(.white).background(Color(red:0.065,green:0.079,blue:0.098))
        let data=try DashboardJPEG.encode(card)
        XCTAssertGreaterThan(data.count,5000)
        if let path=ProcessInfo.processInfo.environment["GOLD_CARD"] {try data.write(to:URL(fileURLWithPath:path))}
    }
}
