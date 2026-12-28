import Foundation

let appVersion=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "dev"

// Holds expensive results between view redraws.
final class Cache<Value> {
    private var items=[String:Value]()
    private(set) var misses=0
    func get(_ key:String,_ make:()->Value)->Value {
        if let hit=items[key] {return hit}
        if items.count>=64 {items.removeAll()}
        misses+=1
        let value=make()
        items[key]=value
        return value
    }
    func clear(){items.removeAll()}
}
// Grades one top scoring choice per completed game, using earlier dates only.
struct ScoringAudit:Equatable {
    var year=0,games=0,team=0,first=0,firstTD=0,anytime=0,window=0
    var through=""
    static func run(_ schedule:[Forecast],_ archive:PlayArchive,year:Int)->Self {
        var r=Self();r.year=year
        for f in schedule where f.game.year==year && f.game.final {
            if Task.isCancelled {break}
            guard let events=archive[f.id]?.events,let m=ScoreModel(f,schedule,archive),let a=m.top,let b=m.topTD,let c=m.lead else{continue}
            r.games+=1;r.through=f.game.day
            if let e=events.first {
                if e.team==(f.home>f.away ? f.game.home : f.game.away) {r.team+=1}
                if e.slot==m.firstWindow {r.window+=1}
                if e.player==a.name && e.team==a.team && e.kind==a.kind {r.first+=1}
            }
            if let t=events.first(where:{$0.kind=="TD"}),t.team==b.team,t.player==b.name {r.firstTD+=1}
            if events.contains(where:{$0.kind=="TD" && $0.team==c.team && $0.player==c.name}) {r.anytime+=1}
        }
        return r
    }
}
