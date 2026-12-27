import Foundation

func windowLabel(_ i:Int)->String {
    let start = 15-5*(i%3)
    return "Q\(i/3+1)  \(start):00–\(start-5):00"
}
struct Candidate:Identifiable,Codable {
    let team:String, name:String, kind:String
    let first:Double, firstTD:Double, rate:Double, weights:[Double]
    let plays:Int, red:Int, scores:Int
    var id:String {team+" "+name+" "+kind}
    var anytime:Double {1-exp(-rate)}
    func inSlot(_ i:Int)->Double {1-exp(-rate*weights[i])}
    var peak:Int {weights.indices.max{weights[$0]<weights[$1]} ?? 0}
}
struct ScoreModel:Codable {
    var rows = [Candidate]()
    var firstBins = Array(repeating:0.0,count:12)
    var firstTDTime = Array(repeating:0.0,count:12)
    var homeOpens = 0.0, firstTDHome = 0.0, noScore = 0.0, noTD = 0.0
    var games = 0, available = [String](), excluded = [String]()
    var firstWindow:Int {firstBins.indices.max{firstBins[$0]<firstBins[$1]} ?? 0}
    var top:Candidate? {rows.max{$0.first<$1.first}}
    var topTD:Candidate? {rows.max{$0.firstTD<$1.firstTD}}
    var lead:Candidate? {rows.filter{$0.kind=="TD"}.max{$0.anytime<$1.anytime}}
    static func reportedOut(_ id:String)->Set<String> {
        id=="2026_16_SF_KC" ? ["SF D.Samuel","SF M.Evans","SF I.Guerendo","SF D.Puni","SF D.Lenoir","KC F.Anudike-Uzomah","KC O.Norman-Lott"] : []
    }
    init?(_ f:Forecast,_ schedule:[Forecast],_ archive:PlayArchive,omit:Set<String> = []) {
        let g = f.game
        let history = schedule.lazy.filter{$0.game.day<g.day && $0.game.year>=g.year-2 && $0.game.final && archive[$0.id] != nil}
        let sample = Array(history.suffix(540))
        games = sample.count
        guard games>=32 else{return nil}
        excluded = omit.sorted()
        var td = Array(repeating:1.0,count:12), fg = td
        var openTD = 0.0, openFG = 0.0
        for match in sample {
            let events = archive[match.id]!.events
            if let e = events.first {
                firstBins[e.slot]+=1
                if e.kind=="TD" {openTD+=1}
                if e.kind=="FG" {openFG+=1}
            } else {noScore+=1}
            if let e = events.first(where:{$0.kind=="TD"}) {firstTDTime[e.slot]+=1}
            else {noTD+=1}
            for e in events {
                if e.kind=="TD" {td[e.slot]+=1}
                if e.kind=="FG" {fg[e.slot]+=1}
            }
        }
        let n = Double(games)
        firstBins = firstBins.map{$0/n};firstTDTime = firstTDTime.map{$0/n}
        noScore /= n; noTD /= n
        let tdTotal = td.reduce(0,+),fgTotal = fg.reduce(0,+)
        td = td.map{$0/tdTotal};fg = fg.map{$0/fgTotal}
        let share = max(0.12,min(0.88,f.home/max(1,f.sum)))
        homeOpens = share*(1-noScore)
        firstTDHome = share*(1-noTD)
        for team in [g.away,g.home] {
            let recent = Array(sample.filter{$0.game.home==team || $0.game.away==team}.suffix(8).reversed())
            guard recent.count>=3 else{return nil}
            let teamShare = team==g.home ? share : 1-share
            let points = max(1,team==g.home ? f.home : f.away)
            var usage = [String:Usage](), active = Set<String>()
            var tdMass = [String:Double](), kickMass = [String:Double]()
            var timing = [String:[Int]]()
            for (i,m) in recent.enumerated() {
                let box = archive[m.id]!
                let scale = pow(0.81,Double(i))
                for (name,p) in box.usage[team] ?? [:] where !name.isEmpty {
                    if i<3 && (p.touches+p.kicks+p.td)>0 {active.insert(name)}
                    usage[name,default:Usage()].touches += p.touches
                    usage[name,default:Usage()].red += p.red
                    usage[name,default:Usage()].td += p.td
                    usage[name,default:Usage()].kicks += p.kicks
                    usage[name,default:Usage()].made += p.made
                    tdMass[name,default:0] += scale*(Double(p.touches)*0.15+Double(p.red)+Double(p.td)*1.3)
                    kickMass[name,default:0] += scale*Double(p.kicks)
                }
                for event in box.events where event.team==team {
                    timing[event.player+event.kind,default:[]].append(event.slot)
                }
            }
            let eligible = active.filter{!omit.contains(team+" "+$0)}
            available += active.sorted().map{team+" "+$0}
            for kind in ["TD","FG"] {
                let isTD = kind=="TD", mass = isTD ? tdMass : kickMass
                let total = eligible.reduce(0.0){$0+(mass[$1] ?? 0)}
                guard total>0 else{continue}
                let perPoint = (isTD ? tdTotal : fgTotal)/(7*tdTotal+3*fgTotal)
                for name in eligible.sorted() where (mass[name] ?? 0)>0 {
                    let p = usage[name]!
                    let fraction = (mass[name] ?? 0)/total*(isTD ? 0.90 : 0.99)
                    var times = (isTD ? td : fg).map{$0*24}
                    for idx in timing[name+kind] ?? [] {times[idx]+=1}
                    let sum = times.reduce(0,+)
                    let first = teamShare*fraction*(isTD ? openTD : openFG)/n
                    let firstTD = isTD ? teamShare*fraction*(1-noTD) : 0
                    rows.append(Candidate(team:team,name:name,kind:kind,first:first,firstTD:firstTD,rate:points*perPoint*fraction,weights:times.map{$0/sum},plays:isTD ? p.touches : p.kicks,red:p.red,scores:isTD ? p.td : p.made))
                }
            }
        }
        rows.sort{$0.first == $1.first ? $0.id<$1.id : $0.first>$1.first}
    }
}
