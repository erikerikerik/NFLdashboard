import SwiftUI

enum Horizon:String,CaseIterable,Codable {
    case current = "Current season", three = "Last 3 seasons", five = "Last 5 seasons"
    case ten = "Last 10 seasons", all = "All history", adaptive = "Adaptive"
    var years:Int? {
        switch self {
        case .current:return 1
        case .three:return 3
        case .five:return 5
        case .ten:return 10
        default:return nil
        }
    }
    func start(_ season:Int)->Int {years.map{season-$0+1} ?? 1999}
    static func weights(ages:[Int])->[Int:Double] {
        var result=[Int:Double]()
        for (range,mass) in [(0...0,0.40),(1...1,0.25),(2...2,0.15),(3...5,0.12),(6...Int.max,0.08)] {
            let group=ages.filter{range.contains($0)}
            for age in group {result[age]=mass/Double(group.count)}
        }
        let total=ages.sorted().reduce(0.0){$0+(result[$1] ?? 0)}
        return result.mapValues{$0/total}
    }
}

// Each past season contributes an independent end-of-season rating.
// The target season uses the same frozen, pre-day state as the original replay.
struct SeasonState {
    var teams=[String:Strength]()
    var base=21.5
    func estimate(_ game:Game)->(Double,Double){
        let h=teams[teamKey(game.home)] ?? Strength()
        let a=teams[teamKey(game.away)] ?? Strength()
        let home=base+h.attack-a.defense
        let away=base+a.attack-h.defense
        return (home+away,home-away+(game.neutral ? 0:1.9))
    }
}
func teamKey(_ team:String)->String {
    switch team {case "OAK":return "LV";case "SD":return "LAC";case "STL":return "LA";default:return team}
}
struct ForecastBank {
    var rows=[Horizon:[Forecast]]()
    var index=[String:Int]()
    init(_ games:[Game]){
        let byYear=Dictionary(grouping:games,by:{$0.year})
        let years=byYear.keys.sorted()
        let baseline=replay(games)
        rows[.all]=baseline
        for (i,g) in games.enumerated(){index[g.id]=i}
        var past=[Int:SeasonState]()
        var blend=[Forecast]()
        for y in years {
            let season=byYear[y]!
            var end=SeasonState()
            let current=replay(season,ending:{end=$0})
            rows[.current,default:[]]+=current
            for mode in [Horizon.three,.five,.ten] {
                let window=years.filter{$0>=mode.start(y) && $0<=y}.flatMap{byYear[$0]!}
                rows[mode,default:[]]+=replay(window).suffix(season.count)
            }
            let ages=past.keys.map{y-$0}.sorted()
            let before=Horizon.weights(ages:ages)
            let after=Horizon.weights(ages:[0]+ages)
            let first=season.first{$0.final}?.day
            for f in current {
                let weights=(first.map{$0<f.game.day} ?? false) ? after:before
                var total=f.sum*(weights[0] ?? 0),margin=f.diff*(weights[0] ?? 0)
                for age in ages {
                    let (sum,diff)=past[y-age]!.estimate(f.game)
                    total+=sum*(weights[age] ?? 0)
                    margin+=diff*(weights[age] ?? 0)
                }
                if weights.isEmpty {total=f.sum;margin=f.diff}
                blend.append(Forecast(game:f.game,sum:total,diff:margin,record:baseline[blend.count].record))
            }
            if first != nil {past[y]=end}
        }
        rows[.adaptive]=blend
    }
    func find(_ id:String,_ mode:Horizon)->Forecast? {
        guard let i=index[id] else{return nil}
        return rows[mode]?[i]
    }
}
struct HistoryComparison:View {
    @EnvironmentObject var s:Store
    let f:Forecast
    var body:some View {
        if let short=s.bank.find(f.id,.three),let full=s.bank.find(f.id,.all) {
            let a=s.preview(short,mode:.three).win
            let b=s.preview(full,mode:.all).win
            let flip=(a-0.5)*(b-0.5)<0
            VStack(alignment:.leading,spacing:8){
                HStack {
                    Text("TEAM HISTORY").tagStyle()
                    Text(s.horizon.rawValue).bold().foregroundStyle(lime)
                    Spacer()
                    if flip {Label("Different favorites",systemImage:"arrow.left.arrow.right").foregroundStyle(sky)}
                    Text(one(abs(a-b)*100)+" pp gap").bold()
                }
                HStack {
                    Text(f.game.home+" win chance").bold()
                    Spacer()
                    Text("Last 3 seasons   "+pct(a)).foregroundStyle(sky)
                    Spacer()
                    Text("All history   "+pct(b))
                }.monospacedDigit()
                Text(note).font(.caption).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            }.tile()
        }
    }
    var note:String {
        if s.horizon == .adaptive {return "Experimental  •  Current 40%   /   Previous 25%   /   Two back 15%   /   Three to five back 12%   /   Older 8%. Missing groups redistribute."}
        let year=f.game.year
        let start=max(s.horizon.start(year),s.years.last ?? year)
        let span=start==year ? String(year):"\(start)–\(year)"
        return "Team ratings and referee history use \(span) through the prior day. The gap measures sensitivity to history length."
    }
}
