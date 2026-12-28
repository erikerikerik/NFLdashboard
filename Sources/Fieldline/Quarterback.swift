import SwiftUI

// Points added to the home margin because a listed starter differs from the team's recent starters.
struct QBDelta:Codable,Equatable {
    let away,home:Double
    let awayName,homeName:String?
    var points:Double {home-away}
}
// Each passer carries a running average of his team's margin in his starts, shrunk toward a new starter.
// Constants were chosen on 2006–22 only. See Research/quarterback.py.
struct QuarterbackBook {
    static let weight=0.674, prior=20.0, rookie = -6.0, fade=0.97, clip=28.0, window=10
    static let unknown="new"
    var deltas=[String:QBDelta]()
    var names=[String:String]()
    var starters=[(team:String,year:Int,id:String)]()

    // Overrides map "gameID|TEAM" to a passer ID and only affect unfinished games.
    init(_ games:[Game] = [],overrides:[String:String] = [:]) {
        var totals=[String:(sum:Double,starts:Double)]()
        var recent=[String:[String]]()
        var pending=[(id:String,team:String,margin:Double)]()
        var day="",seen=Set<String>()
        func value(_ id:String)->Double {
            let t=totals[id] ?? (0,0)
            return (t.sum+Self.prior*Self.rookie)/(t.starts+Self.prior)
        }
        for g in games {
            if day != g.day {
                day=g.day
                for p in pending {
                    let t=totals[p.id] ?? (0,0)
                    totals[p.id]=(t.sum*Self.fade+p.margin,t.starts*Self.fade+1)
                    recent[p.team]=Array(((recent[p.team] ?? [])+[p.id]).suffix(Self.window))
                }
                pending.removeAll()
            }
            if let id=g.homeQB {names[id]=g.homeQBName ?? id}
            if let id=g.awayQB {names[id]=g.awayQBName ?? id}
            func pick(_ code:String,_ listed:String?)->String? {g.final ? listed : overrides[g.id+"|"+code] ?? listed}
            func edge(_ code:String,_ id:String?)->Double {
                guard let id,let last=recent[teamKey(code)],!last.isEmpty else{return 0}
                return Self.weight*(value(id)-last.reduce(0){$0+value($1)}/Double(last.count))
            }
            let a=pick(g.away,g.awayQB),h=pick(g.home,g.homeQB)
            func label(_ id:String?)->String? {id.map{$0==Self.unknown ? "First-time starter" : names[$0] ?? $0}}
            deltas[g.id]=QBDelta(away:edge(g.away,a),home:edge(g.home,h),awayName:label(a),homeName:label(h))
            guard g.final else{continue}
            for (code,id,margin) in [(g.home,g.homeQB,g.margin),(g.away,g.awayQB,-g.margin)] {
                guard let id else{continue}
                let team=teamKey(code)
                pending.append((id,team,max(-Self.clip,min(Self.clip,margin))))
                if seen.insert("\(team)|\(g.year)|\(id)").inserted {starters.append((team,g.year,id))}
            }
        }
    }
    func options(_ team:String?,since year:Int)->[(id:String,name:String)] {
        let ids=Set(starters.filter{(team==nil || $0.team==team.map(teamKey)) && $0.year>=year}.map{$0.id})
        return ids.map{($0,names[$0] ?? $0)}.sorted{$0.1<$1.1}
    }
}
extension Forecast {
    func withQB(_ delta:QBDelta?)->Self {
        var copy=self
        let change=(delta?.points ?? 0)-(qb?.points ?? 0)
        copy.diff+=change
        if let raw=original {copy.original=raw+change}
        copy.qb=delta
        return copy
    }
}
extension Store {
    func rebuildQuarterbacks(){
        qbs=QuarterbackBook((bank.rows[.all] ?? []).map{$0.game},overrides:qbOverrides)
    }
    func setQB(_ id:String?,_ team:String,_ g:Game){
        qbOverrides[g.id+"|"+team]=id
        UserDefaults.standard.set(qbOverrides,forKey:"quarterbacks")
        rebuildQuarterbacks()
    }
    func applyQB(_ f:Forecast)->Forecast {f.withQB(useQB ? qbs.deltas[f.id] : nil)}
    // The selected referee and quarterback settings, before the opt-in experiment.
    func tuned(_ f:Forecast)->Forecast {applyQB(f.adjusted(useRef))}
}
struct QBView:View {
    @EnvironmentObject var s:Store
    let f:Forecast
    var printing=false
    var g:Game {f.game}
    var delta:QBDelta? {s.qbs.deltas[g.id]}
    var body:some View {
        VStack(alignment:.leading,spacing:8){
            HStack {
                Label("Starting quarterbacks",systemImage:"figure.american.football").font(.headline)
                Spacer()
                if printing {Text(s.useQB ? "QB adjustment on" : "QB adjustment off").foregroundStyle(lime)}
                else {Toggle("QB adjustment",isOn:$s.useQB).toggleStyle(.switch).tint(lime)}
            }
            row(g.away,delta?.awayName,delta?.away ?? 0,sky)
            row(g.home,delta?.homeName,delta?.home ?? 0,lime)
            HStack {
                Text(g.home+" win chance")
                Text("Off  "+pct(f.withQB(nil).win)).foregroundStyle(s.useQB ? dim : lime)
                Text("On  "+pct(f.withQB(delta).win)).foregroundStyle(s.useQB ? lime : dim)
            }
            Text("Points compare this starter with the team’s last 10 starts. "+(g.final ? "" : "Check the starter before kickoff and use Change for a late switch.")).font(.caption).foregroundStyle(dim)
        }.monospacedDigit().tile()
    }
    func row(_ team:String,_ name:String?,_ points:Double,_ color:Color)->some View {
        HStack {
            Text(team).bold().foregroundStyle(color).frame(width:38,alignment:.leading)
            Text(name ?? "No starter listed")
            if !g.final,s.qbOverrides[g.id+"|"+team] != nil {Text("Manual selection").font(.caption).foregroundStyle(dim)}
            Spacer()
            Text(name==nil ? "Unchanged" : String(format:"%+.1f pts",points)).foregroundStyle(dim)
            if !g.final && !printing {
                Menu("Change") {
                    Button("Use listed starter"){s.setQB(nil,team,g)}
                    Button("First-time starter"){s.setQB(QuarterbackBook.unknown,team,g)}
                    Divider()
                    ForEach(s.qbs.options(team,since:g.year-1),id:\.id){q in Button(q.name){s.setQB(q.id,team,g)}}
                    Menu("Other teams") {
                        ForEach(s.qbs.options(nil,since:g.year-2),id:\.id){q in Button(q.name){s.setQB(q.id,team,g)}}
                    }
                }.fixedSize()
            }
        }
    }
}
