import SwiftUI
struct History:View {
    @EnvironmentObject var s:Store
    @State var cutoff = 50
    @State var long = false
    var body:some View {
        let list = s.all.filter{$0.game.final && (long ? $0.game.year>=2016 : $0.game.year==s.year)}.map{s.applyTrial(s.tuned($0))}
        let floor = Double(cutoff)/100
        let paired = list.filter{$0.market != nil && $0.market != 0.5 && $0.win != 0.5 && max($0.win,1-$0.win)>=floor}
        Text("HISTORICAL TEST    /    NFL").tagStyle()
        Text("Season replay").font(.largeTitle.bold())
        if s.experimental {TrialAudit()}
        GoldAudit(start:s.year,end:s.year)
        ReplayComparison()
        HStack {
            Picker("Season",selection:$s.year){ForEach(s.years,id:\.self){Text(String($0))}}.disabled(long).frame(width:150).onChange(of:s.year){_,_ in s.week=s.weeks.first ?? 1}
            Toggle("2016 onward",isOn:$long)
            Spacer()
            Picker("Minimum confidence",selection:$cutoff){ForEach([50,55,60,65,70,75,80],id:\.self){Text(String($0)+"%")}}.frame(width:230)
        }
        HStack(spacing:24) {
            Toggle("QB adjustment",isOn:$s.useQB)
            Toggle("Referee adjustment",isOn:$s.useRef)
        }.toggleStyle(.switch).tint(lime)
        Text(String(list.count)+" completed games  •  Forecasts use earlier results only.").foregroundStyle(dim)
        VStack(spacing:16){
            HStack {Text("MARKET");Spacer();Text("W  /  L  /  PUSH").frame(width:180);Text("HIT RATE").frame(width:92);Text("BRIER").frame(width:74)}.tagStyle()
            ForEach(0..<3,id:\.self){m in
                Divider()
                summary(markets[m],Stats(list,m,floor))
            }
        }.tile()
        VStack(alignment:.leading,spacing:14){
            Text("Same-game comparison").font(.title2.bold())
            Text("Only games with a clear moneyline favorite and a qualifying model pick.").foregroundStyle(dim)
            summary("Fieldline",Stats(paired,0))
            summary("Market favorite",Stats(paired,3))
        }.tile()
        Text("Confidence check").font(.title2.bold())
        ForEach(5..<10,id:\.self){i in
            let group = list.filter{min(9,Int(max($0.win,1-$0.win)*10))==i}
            let a = Stats(group,0)
            HStack {
                Text(String(i*10)+"–"+String(i*10+10)+"%").frame(width:80,alignment:.leading)
                ProgressView(value:Double(a.won)/Double(max(1,a.n))).tint(sky)
                Text(a.rate).frame(width:70)
                Text(String(a.n)+" games").foregroundStyle(dim).frame(width:100,alignment:.trailing)
            }
        }
        Text("Bands show all winner forecasts before filtering. Pushes and ties are excluded from hit rates and Brier scores. Lower Brier scores mean better probability estimates. Missing lines and exact 50% calls are skipped. Historical lines may be closing prices. This is a replay, not a live track record.").foregroundStyle(dim)
    }
    func summary(_ title:String,_ stats:Stats)->some View {
        HStack {
            Text(title).bold();Spacer()
            Text("\(stats.won)  /  \(stats.lost)  /  \(stats.pushes)").frame(width:180)
            Text(stats.rate).foregroundStyle(lime).font(.title3.bold()).frame(width:92)
            Text(stats.n==0 ? "—" : String(format:"%.3f",stats.error/Double(stats.n))).frame(width:74)
        }.monospacedDigit()
    }
}
struct SavedQB:View {
    let f:Forecast
    var body:some View {
        if let q=f.qb {
            let away:String=q.awayName ?? "not listed"
            let home:String=q.homeName ?? "not listed"
            Text("Quarterbacks  •  \(f.game.away) \(away)   /   \(f.game.home) \(home)").foregroundStyle(dim)
        }
    }
}
struct SavedPicks:View {
    let f:Forecast
    let g:Game
    var body:some View {
        ForEach(0..<3,id:\.self){m in
            HStack {
                Text(markets[m]).frame(width:100,alignment:.leading)
                Text(f.pick(m))
                Spacer()
                if let p = f.probability(m){Text(pct(max(p,1-p)))}
                Text(grade(f,g,m)).foregroundStyle(lime).frame(width:75)
            }
        }
    }
}
struct Ledger:View {
    @EnvironmentObject var s:Store
    var body:some View {
        Text("LOCAL RECORD    /    V1").tagStyle()
        Text("Saved picks").font(.largeTitle.bold())
        Text("Save a matchup before kickoff. Refresh NFL data after the game to grade each original pick against the final score.").foregroundStyle(dim)
        if s.book.isEmpty {
            ContentUnavailableView("No picks saved",systemImage:"bookmark",description:Text("Choose an upcoming game and click Save forecast."))
            Button("Show upcoming games"){s.jump()}
        } else {
            let graded = s.book.map {e in (e,s.all.first{$0.id==e.id}?.game ?? e.f.game)}
            HStack {
                ForEach(0..<3,id:\.self){m in
                    let results = graded.map{grade($0.0.f,$0.1,m)}
                    let w = results.filter{$0=="Win"}.count, l = results.filter{$0=="Loss"}.count
                    VStack {Text(markets[m]);Text("\(w) W  ·  \(l) L").font(.title2.bold()).foregroundStyle(lime)}.frame(maxWidth:.infinity).tile()
                }
            }
            ForEach(s.book){e in
                let g = s.all.first{$0.id==e.id}?.game ?? e.f.game
                VStack(alignment:.leading,spacing:12){
                    HStack {Text(g.away+" at "+g.home+"   ·   "+g.day).font(.headline);Spacer();Text("Saved "+e.stamp.formatted()).foregroundStyle(dim)}
                    if e.f.trial != nil {TrialCard(f:e.f)}
                    Text("Team history  •  "+(e.horizon ?? .all).rawValue).foregroundStyle(dim)
                    SavedQB(f:e.f)
                    Text((e.f.game.referee ?? "No referee recorded") + (e.f.enabled==true ? "  ·  Adjustment on" : "  ·  Adjustment off")).foregroundStyle(dim)
                    if let m = e.scoring,let a = m.top,let b = m.topTD,let c = m.lead {
                        DisclosureGroup("Saved scoring forecast") {
                            VStack(alignment:.leading,spacing:5){
                                Text("First points   "+a.id+"   "+pct(a.first)+"     •     "+windowLabel(m.firstWindow))
                                Text("First TD   "+b.id+"   "+pct(b.firstTD))
                                Text("Anytime TD   "+c.id+"   "+pct(c.anytime))
                                if g.final,let box = s.plays[e.id] {
                                    Text("Actual first points   "+describe(box.events.first)).foregroundStyle(sky)
                                    Text("Actual first TD   "+describe(box.events.first{$0.kind=="TD"})).foregroundStyle(sky)
                                    let hit = box.events.contains{$0.team==c.team && $0.player==c.name && $0.kind=="TD"}
                                    Text(hit ? "Anytime TD hit" : "Anytime TD miss")
                                }
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }
                    SavedPicks(f:e.f,g:g)
                }.tile()
            }
        }
    }
}

struct ReplayComparison:View {
    @EnvironmentObject var s:Store
    var body:some View {
        let end=(s.years.first ?? s.year)-1
        let start=end-2
        GoldAudit(start:start,end:end)
        VStack(alignment:.leading,spacing:10){
            Text("Three completed seasons  •  \(String(start))–\(String(end))").font(.headline)
            Text("Regular season only. All confidence levels. Choose a row to use its history setting.").font(.caption).foregroundStyle(dim)
            HStack{
                Text("HISTORY");Spacer()
                ForEach(["PICKS","WINNER","BRIER","SPREAD","TOTAL"],id:\.self){Text($0).frame(width:76,alignment:.trailing)}
            }.tagStyle()
            ForEach(Horizon.allCases,id:\.self){mode in
                let sample=(s.bank.rows[mode] ?? []).filter{f in
                    let g=f.game
                    return g.final && (start...end).contains(g.year) && g.week<=(g.year>=2021 ? 18:17)
                }.map{s.applyTrial(s.tuned($0))}
                let w=Stats(sample,0)
                let values=[String(w.n),w.rate,w.n>0 ? String(format:"%.4f",w.error/Double(w.n)):"—",Stats(sample,1).rate,Stats(sample,2).rate]
                Button {s.horizon=mode} label:{
                    HStack{
                        Text(mode.rawValue)
                        Spacer()
                        ForEach(values.indices,id:\.self){i in Text(values[i]).frame(width:76,alignment:.trailing)}
                    }.contentShape(Rectangle()).foregroundStyle(mode==s.horizon ? lime:.white)
                }.buttonStyle(.plain)
            }
            Text("Picks count graded winner calls. Ties, pushes, passes and missing lines are skipped. Lower Brier is better.").font(.caption).foregroundStyle(dim)
        }.monospacedDigit().tile()
    }
}
