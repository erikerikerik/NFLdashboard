import SwiftUI

struct ScorePage:View {
    @EnvironmentObject var s:Store
    let f:Forecast
    let showActual:Bool
    let events:[ScorePlay]
    let status:String
    func matching(_ p:Candidate)->[ScorePlay] {events.filter{$0.matches(p)}}
    func marked(_ p:Candidate?)->[ScorePlay] {
        if mode==0 {return Array(events.prefix(1))}
        if mode==1 {return Array(events.filter{$0.kind=="TD"}.prefix(1))}
        return p.map(matching) ?? []
    }
    func shownRows(_ m:ScoreModel)->[Candidate] {
        m.rows.enumerated().compactMap{idx,p in (full || idx<8 || !matching(p).isEmpty) ? p : nil}
    }
    var g:Game {f.game}
    @Binding var mode:Int
    @Binding var pick:String
    @State var lineup = false
    @Binding var full:Bool
    @Binding var replayOpen:Bool
    var printing = false
    var body:some View {
        VStack(alignment:.leading,spacing:12){
        HStack {
            Text("Scoring forecast").font(.title2.bold())
            Text("REGULATION").tagStyle()
            Spacer()
            if !g.final && !printing {
                Button("Lineup"){lineup.toggle()}.popover(isPresented:$lineup){lineupView}
            }
        }.padding(.top,5).id("scoring")
        if let m = s.model(f) {
            HStack(spacing:12) {
                highlight("FIRST POINTS",m.top,m.top?.first,sky)
                highlight("FIRST TOUCHDOWN",m.topTD,m.topTD?.firstTD,lime)
                highlight("ANYTIME TD",m.lead,m.lead?.anytime,lime)
            }
            HStack {
                Text("Scores first").bold()
                Text(g.away+"  "+pct(1-m.noScore-m.homeOpens)).foregroundStyle(sky)
                Text(g.home+"  "+pct(m.homeOpens)).foregroundStyle(lime)
                Spacer()
                if !m.excluded.isEmpty {Text("\(m.excluded.count) excluded").foregroundStyle(dim)}
                Text("\(m.games) prior games").foregroundStyle(dim)
            }
            if showActual {
                if events.isEmpty {Text(status).foregroundStyle(actualColor)}
                else if printing {
                    VStack(alignment:.leading,spacing:9) {
                        Text("Actual scoring plays").font(.headline).foregroundStyle(actualColor)
                        ActualLog(events:events)
                    }.tile()
                } else {
                    DisclosureGroup {
                        ActualLog(events:events).padding(.top,6)
                    } label:{
                        HStack{
                            Text("Actual").bold()
                            Text(describe(events.last))
                            Spacer()
                            Text("\(events.count) scoring plays").font(.caption)
                        }.foregroundStyle(actualColor)
                    }.tile()
                }
            } else if !printing,g.final,let events = s.plays[f.id]?.events {
                DisclosureGroup("Actual first score   ·   "+describe(events.first)){
                    ForEach(events.indices,id:\.self){i in Text(describe(events[i])).frame(maxWidth:.infinity,alignment:.leading)}
                }.tile()
            }
            clock(m).id("clock")
            players(m).id("players")
            if !printing || replayOpen {
            ReportSection(title:"Scoring replay",expanded:$replayOpen,printing:printing) {
                VStack(alignment:.leading,spacing:8) {
                    if let r = s.audit {
                        Text("\(String(r.year)) season   •   \(r.games) completed games through \(r.through)").bold()
                        Text("First team   \(r.team) / \(r.games)     •     First scorer   \(r.first) / \(r.games)     •     First TD scorer   \(r.firstTD) / \(r.games)")
                        Text("Anytime TD leader   \(r.anytime) / \(r.games)     •     First scoring window   \(r.window) / \(r.games)")
                    } else if printing {Text("Replay not calculated.")}
                    else {HStack {ProgressView().controlSize(.small);Text("Grading completed games…")}}
                    Text("Uses earlier dates only and All history, with quarterback and referee adjustments off and no injury exclusions. Each measure grades one top pick per game.").foregroundStyle(dim)
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.top,8)
                .task(id:s.audit==nil){if !printing {await s.runAudit()}}
            }.tile()
            }
            Text("Estimates use recent carries, targets, red-zone plays and scoring history. Field goals count toward first points. Passing a touchdown earns no scorer credit. Extra points, conversions and overtime are excluded. Review Lineup for absences. Player names use the feed’s abbreviations.").font(.caption).foregroundStyle(dim)
        } else {
            ContentUnavailableView("More play history needed",systemImage:"clock.arrow.circlepath",description:Text("Use Update scoring data for this season and the two before it. Forecasts require 32 prior games and three per team."))
            if showActual {
                if events.isEmpty {Text(status).foregroundStyle(actualColor)}
                else {ActualLog(events:events).tile()}
            } else if let box = s.plays[f.id],g.final {
                ForEach(box.events.indices,id:\.self){i in Text(describe(box.events[i]))}
            }
        }
    }
    }
    func highlight(_ title:String,_ p:Candidate?,_ v:Double?,_ color:Color)->some View {
        VStack(alignment:.leading,spacing:5) {
            Text(title).tagStyle()
            Text(p.map{$0.team+"   "+$0.name} ?? "—").font(.headline).lineLimit(1).minimumScaleFactor(0.75)
            HStack(alignment:.firstTextBaseline) {
                Text(v.map(pct) ?? "—").font(.system(size:28,weight:.bold,design:.rounded)).foregroundStyle(color)
                Text(p?.kind ?? "").foregroundStyle(dim)
            }
            if showActual {
                let event = title=="FIRST POINTS" ? events.first : (title=="FIRST TOUCHDOWN" ? events.first{$0.kind=="TD"} : p.flatMap{matching($0).first})
                Text(event.map{describe($0)} ?? "—").foregroundStyle(actualColor).font(.caption.bold()).lineLimit(2).frame(height:28,alignment:.topLeading)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).tile()
    }
    var lineupView:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Include in scorer estimates").font(.headline)
            Text("Based on recent usage. Confirm availability before saving. Exclusions redistribute the team’s chances among remaining players.").foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
            ScrollView {
                ForEach(Array(Set((s.model(f)?.available ?? [])+Array(s.excluded(f)))).sorted(),id:\.self){name in
                    Toggle(name,isOn:Binding(get:{!s.excluded(f).contains(name)},set:{included in
                        var list = s.excluded(f)
                        if included {list.remove(name)} else {list.insert(name)}
                        s.setExcluded(list,f)
                    })).frame(maxWidth:.infinity,alignment:.leading)
                }
            }.frame(height:310)
            HStack{Button("Reset"){s.setExcluded([],f)};Spacer();Button("Done"){lineup=false}}
        }.frame(width:320).padding()
    }
    func clock(_ m:ScoreModel)->some View {
        let player = m.rows.first{$0.id==pick} ?? m.lead ?? m.top
        let values = mode==0 ? m.firstBins : (mode==1 ? m.firstTDTime : (0..<12).map{player?.inSlot($0) ?? 0})
        let hits = marked(player)
        let best = values.indices.max{values[$0]<values[$1]} ?? 0
        return VStack(alignment:.leading,spacing:12){
            HStack{
                Text("Game clock").font(.title2.bold())
                Spacer()
                if printing {
                    Text(mode==0 ? "First points" : mode==1 ? "First touchdown" : player?.id ?? "Player").bold().foregroundStyle(lime)
                } else {
                Picker("",selection:$mode){Text("First points").tag(0);Text("First TD").tag(1);Text("Player").tag(2)}.labelsHidden().pickerStyle(.segmented).frame(width:300)
            }
            }
            if mode==2 && !printing {
                Picker("Scorer",selection:Binding(get:{player?.id ?? ""},set:{pick=$0})){
                    ForEach(m.rows){p in Text(p.id).tag(p.id)}
                }.frame(width:265)
            }
            HStack(alignment:.bottom,spacing:4){
                ForEach(0..<12,id:\.self){i in
                    VStack(spacing:5){
                        Text(values[i]==0 ? "—" : pct(values[i])).font(.system(size:11,weight:.medium,design:.rounded)).monospacedDigit()
                        RoundedRectangle(cornerRadius:4).fill(best==i ? lime : sky.opacity(0.72)).frame(height:max(3,64*values[i]/max(0.001,values[best])))
                        Text(["15–10","10–5","5–0"][i%3]).font(.caption2).foregroundStyle(dim)
                    }.frame(maxWidth:.infinity)
                        .padding(.vertical,4)
                        .background(RoundedRectangle(cornerRadius:5).fill(hits.contains{$0.slot==i} ? actualColor.opacity(0.17) : Color.clear))
                        .overlay(alignment:.bottom) {
                            if hits.contains(where:{$0.slot==i}) {Capsule().fill(actualColor).frame(height:3)}
                        }.help(windowLabel(i)+"   "+pct(values[i]))
                }
            }
            if showActual {
                HStack(alignment:.top) {
                    Image(systemName:"circle.fill").font(.caption2)
                    Text("Actual").bold()
                    Text(hits.isEmpty ? (events.isEmpty ? status : "No matching score recorded.") : hits.map{describe($0)}.joined(separator:"   •   "))
                    Spacer()
                }.foregroundStyle(actualColor).font(.callout)
            }
            HStack {ForEach(1...4,id:\.self){q in Text("Q\(q)").tagStyle().frame(maxWidth:.infinity)}}
            HStack{
                Text("Peak  "+windowLabel(best)+"   ·   "+pct(values[best])).bold().foregroundStyle(lime)
                Spacer()
                Text(mode==2 ? "At least one score in each window" : "League history   ·   minutes remaining").font(.caption).foregroundStyle(dim)
            }
        }.tile()
    }
    func players(_ m:ScoreModel)->some View {
        VStack(alignment:.leading,spacing:10){
            HStack{Text("Scorer probabilities").font(.title2.bold());Spacer();if !printing {Button(full ? "Show leaders" : "All players"){full.toggle()}}}
            HStack {
                Text("PLAYER");Spacer()
                Text("FIRST PTS").frame(width:80)
                Text("FIRST TD").frame(width:80)
                Text("ANYTIME").frame(width:78)
                Text("BEST WINDOW").frame(width:158)
            }.tagStyle()
            ForEach(shownRows(m)){p in
                Divider()
                Button {pick=p.id;mode=2} label:{
                    HStack {
                        Text(p.team).bold().foregroundStyle(p.team==g.away ? sky : lime).frame(width:35,alignment:.leading)
                        Text(p.name).lineLimit(1)
                        Text(p.kind).font(.caption).foregroundStyle(dim)
                        Spacer()
                        Text(pct(p.first)).frame(width:80).foregroundStyle(events.first?.matches(p)==true ? actualColor : Color.primary)
                        Text(p.kind=="TD" ? pct(p.firstTD) : "—").frame(width:80).foregroundStyle(events.first(where:{$0.kind=="TD"})?.matches(p)==true ? actualColor : Color.primary)
                        Text(pct(p.anytime)).bold().frame(width:78).foregroundStyle(matching(p).isEmpty ? Color.primary : actualColor)
                        Text(windowLabel(p.peak)+"  "+pct(p.inSlot(p.peak))).font(.caption).frame(width:158)
                    }.monospacedDigit().contentShape(Rectangle()).foregroundStyle(mode==2 && pick==p.id ? lime : .white)
                }.buttonStyle(.plain).help("\(p.plays) opportunities, \(p.red) red-zone plays, \(p.scores) scores in the recent sample")
                if !matching(p).isEmpty {
                    HStack {
                        Image(systemName:"checkmark.circle.fill")
                        Text("Actual  ·  "+matching(p).map{$0.clock}.joined(separator:"    /    "))
                        Spacer()
                    }.foregroundStyle(actualColor).font(.caption.bold())
                }
            }
            Text((printing ? "" : "Select a row to chart that player. ")+"Anytime and best window refer to the event shown, TD or FG. Unlisted scorers and safeties retain some probability.").foregroundStyle(dim).font(.caption)
        }.tile()
    }
}
func describe(_ e:ScorePlay?)->String {
    guard let e else{return "No regulation score"}
    return e.clock+"   "+e.team+"   "+e.player+"   "+e.kind
}
