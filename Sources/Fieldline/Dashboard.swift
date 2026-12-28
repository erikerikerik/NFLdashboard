import SwiftUI
let lime = Color(red:0.77,green:0.96,blue:0.38), sky = Color(red:0.41,green:0.78,blue:1)
let panel = Color(red:0.113,green:0.137,blue:0.164), dim = Color(white:0.69)
let markets = ["Winner","Spread","Total","Favorite"]
let teams = Dictionary(uniqueKeysWithValues:"ARI Cardinals|ATL Falcons|BAL Ravens|BUF Bills|CAR Panthers|CHI Bears|CIN Bengals|CLE Browns|DAL Cowboys|DEN Broncos|DET Lions|GB Packers|HOU Texans|IND Colts|JAX Jaguars|KC Chiefs|LA Rams|LAC Chargers|LV Raiders|MIA Dolphins|MIN Vikings|NE Patriots|NO Saints|NYG Giants|NYJ Jets|PHI Eagles|PIT Steelers|SEA Seahawks|SF 49ers|TB Buccaneers|TEN Titans|WAS Washington|OAK Raiders|SD Chargers|STL Rams".components(separatedBy:"|").map{let p = $0.components(separatedBy:" ");return(p[0],p[1])})
extension View {
    func tile()->some View {padding(14).background(panel,in:RoundedRectangle(cornerRadius:16))}
    func tagStyle()->some View {font(.system(size:11,weight:.bold)).tracking(1.3).foregroundStyle(dim)}
}
@main struct Fieldline:App {
    @StateObject var s = Store()
    var body:some Scene {
        Window("Fieldline",id:"board") {
            Dashboard().environmentObject(s).preferredColorScheme(.dark)
                .frame(minWidth:960,minHeight:600)
                .alert("Fieldline",isPresented:Binding(get:{!s.error.isEmpty},set:{if !$0{s.error=""}})){Button("OK"){s.error=""}} message:{Text(s.error)}
                .onAppear {NSApp.setActivationPolicy(.regular);NSApp.activate(ignoringOtherApps:true)}
        }.defaultSize(width:1240,height:750).windowStyle(.hiddenTitleBar)
    }
}
struct Dashboard:View {
    @EnvironmentObject var s:Store
    var body:some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:12){
                Label("Fieldline",systemImage:"football.fill").font(.system(size:24,weight:.bold,design:.rounded)).foregroundStyle(lime)
                ForEach([0,1,2],id:\.self){ i in
                    Button {s.page=i} label:{
                        Label(["Matchups","Season replay","Saved picks"][i],systemImage:["square.grid.2x2","chart.xyaxis.line","bookmark"][i])
                            .font(.headline).foregroundStyle(s.page==i ? lime : .white)
                            .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Divider()
                HStack(spacing:5) {
                    Picker("Season",selection:Binding(get:{s.year},set:{s.year=$0;s.week=s.weeks.first ?? 1;s.page=0})){
                        ForEach(s.years,id:\.self){Text(String($0))}
                    }.labelsHidden()
                    Picker("Week",selection:Binding(get:{s.week},set:{s.week=$0;s.page=0})){
                        ForEach(s.weeks,id:\.self){Text("Wk "+String($0))}
                    }.labelsHidden().frame(minWidth:80)
                    Button {s.jump()} label:{Image(systemName:"scope")}.buttonStyle(.plain).frame(width:24).help("Next matchup")
                }
                Picker("Team history",selection:$s.horizon) {
                    ForEach(Horizon.allCases,id:\.self){Text($0.rawValue).tag($0)}
                }.labelsHidden().frame(maxWidth:.infinity).help("Team history for matchups and season replay")
                ScrollViewReader {proxy in
                    ScrollView {
                        VStack(spacing:4){
                            ForEach(s.slate){ f in
                                let g = f.game
                                let active = f.id==s.focus?.id && s.page==0
                                Button {s.selected=f.id;s.page=0} label:{
                                    HStack {
                                        Text(g.away+"  @  "+g.home).fontWeight(.semibold)
                                        Spacer()
                                        Text(g.final ? String(g.a!)+"–"+String(g.h!) : String(g.day.suffix(5))).font(.caption.monospacedDigit())
                                    }.padding(.horizontal,10).padding(.vertical,8).foregroundStyle(active ? Color.black : Color.white)
                                        .background(active ? lime : panel,in:RoundedRectangle(cornerRadius:9))
                                }.buttonStyle(.plain).id(f.id)
                            }
                        }
                    }.onAppear{proxy.scrollTo(s.selected,anchor:.center)}.onChange(of:s.selected){_,v in proxy.scrollTo(v,anchor:.center)}
                }
                Button {Task{await s.updatePlays()}} label:{Label(s.progress.isEmpty ? "Update scoring data" : s.progress,systemImage:"clock.arrow.circlepath")}.disabled(!s.progress.isEmpty)
                Text("\(s.plays.count) play logs").font(.caption).foregroundStyle(dim)
                Text("Results through "+(s.all.last{$0.game.final}?.game.day ?? "—")).font(.caption).foregroundStyle(dim)
                Button {Task{await s.refresh()}} label:{Label(s.busy ? "Updating…" : "Refresh NFL data",systemImage:"arrow.clockwise")}.disabled(s.busy)
            }.padding(14).padding(.top,20).frame(width:226).background(Color.black.opacity(0.26))
            if s.page==0,let f = s.focus {
                Match(f:f).id(f.id)
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        if s.page==1 {History()}
                        else if s.page==2 {Ledger()}
                        else {Text("Refresh NFL data to load games.")}
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(20).padding(.top,14)
                }
            }
        }.background(Color(red:0.065,green:0.079,blue:0.098))
    }
}
struct Match:View {
    @State var mode = 0
    @State var pick = ""
    @State var full = false
    @State var weather = ""
    @State var injuries = ""
    @State var expandedReport = false
    @State var replayOpen = false
    @State var board:LiveGame?
    @State var feedError = ""
    @State private var log:[ScorePlay]?
    @State private var logStatus = ""
    var showing:Bool {s.actual && (g.final || s.live)}
    var recorded:[ScorePlay]? {
        guard showing else{return nil}
        if g.final {return s.plays[g.id]?.events}
        return feedError.isEmpty ? log : nil
    }
    var actualScore:String? {
        guard showing else{return nil}
        if g.final,let a = g.a,let h = g.h {return "Final  "+String(a)+" – "+String(h)}
        guard let l = board,l.state != "pre",feedError.isEmpty else{return nil}
        return l.phase+"    "+String(l.away)+" – "+String(l.home)
    }
    var status:String {
        if g.final {return recorded == nil ? "Update scoring data for this game." : "No regulation scores."}
        if !feedError.isEmpty {return "Live updates paused."}
        if board?.state=="pre" {return "Waiting for kickoff."}
        return logStatus.isEmpty ? "Waiting for scoring plays…" : logStatus
    }
    @EnvironmentObject var s:Store
    let f:Forecast
    var g:Game {f.game}
    var body:some View {
        ScrollViewReader {proxy in
            VStack(spacing:0) {
                header.padding(.horizontal,20).padding(.top,10).padding(.bottom,10)
                HStack(spacing:18) {
                    jump(s.live && !g.final ? "Live" : "Overview","rectangle.grid.1x2",s.live && !g.final ? "live" : "overview",proxy)
                    jump("Scoring","timer","scoring",proxy)
                    if s.model(f) != nil {jump("Players","person.2","players",proxy)}
                    jump("Referee & conditions","cloud.sun","conditions",proxy)
                    jump("Simulation","chart.bar","simulation",proxy)
                    Spacer()
                    Menu {
                        Button("Save JPEG…"){exportJPEG(share:false)}.keyboardShortcut("s",modifiers:[.command,.shift])
                        Button("Share JPEG…"){exportJPEG(share:true)}.keyboardShortcut("e",modifiers:[.command,.shift])
                    } label:{Label("JPEG",systemImage:"square.and.arrow.up")}.fixedSize()
                        .help("Save or share the full matchup, including everything below the fold")
                }.padding(.horizontal,20).padding(.bottom,12)
                .onChange(of:s.live){_,on in
                    if on {DispatchQueue.main.async{proxy.scrollTo("live",anchor:.top)}}
                }
                Divider()
                GeometryReader {geo in
                    ScrollView {
                        VStack(alignment:.leading,spacing:14){
                            if s.live && !g.final {
                                LivePanel(f:f,last:$board,failure:$feedError).id("live")
                                Text("PREGAME FORECAST").tagStyle()
                            }
                            Group {
                                if geo.size.width >= 875 {
                                    HStack(spacing:12) {
                                        score.frame(width:(min(geo.size.width,1140)-52)*0.51)
                                        marketsView
                                    }.fixedSize(horizontal:false,vertical:true)
                                } else {
                                    VStack(spacing:12){score;marketsView}
                                }
                            }.id("overview")
                            HistoryComparison(f:f)
                            ScorePage(f:f,showActual:showing,events:recorded ?? [],status:status,mode:$mode,pick:$pick,full:$full,replayOpen:$replayOpen)
                            RefView(f:f).id("conditions")
                            if !g.final { Conditions(g:g,weather:$weather,injuries:$injuries,expanded:$expandedReport) }
                            Distribution(sim:Simulation(f)).id("simulation")
                            Text("Fieldline 1.5  •  Opponent-adjusted scores. Probabilities use a continuous normal approximation. Saved picks retain the lines shown at save time. Data by nflverse.").font(.caption).foregroundStyle(dim)
                        }.frame(maxWidth:1100,alignment:.leading).padding(.horizontal,20).padding(.vertical,14).frame(maxWidth:.infinity)
                    }
                }
            }
        }
        .task(id:showing && !g.final ? board?.checked : nil) {
            guard showing,!g.final,let b=board,b.state != "pre" else{log=nil;logStatus="";return}
            if b.away+b.home==0 {log=[];logStatus="No scores yet.";return}
            do {
                let events = try await ActualFeed.fetch(b,g)
                guard !Task.isCancelled else{return}
                log=events;logStatus="No regulation scores."
            } catch {
                if !Task.isCancelled {log=nil;logStatus="Scoring details pending. Check again on refresh."}
            }
        }
        .onChange(of:s.live){_,on in if !on {board=nil;feedError="";s.actual=false}}
    }
    func jump(_ label:String,_ icon:String,_ target:String,_ proxy:ScrollViewProxy)->some View {
        Button {withAnimation(.easeInOut(duration:0.22)){proxy.scrollTo(target,anchor:.top)}} label:{
            Label(label,systemImage:icon).font(.system(size:12,weight:.semibold)).foregroundStyle(lime)
        }.buttonStyle(.plain)
    }
    var header:some View {
        HStack {
            VStack(alignment:.leading,spacing:6){
                Text(["NFL    /    WEEK",String(g.week),"   /   ",g.day,g.time,g.time.isEmpty ? "" : "ET"].joined(separator:" ")).tagStyle()
                Text((teams[g.away] ?? g.away)+" at "+(teams[g.home] ?? g.home)).font(.largeTitle.bold())
            }
            Spacer()
            Toggle("Actual",isOn:Binding(get:{showing},set:{on in
                if on && !g.final {s.live=true}
                s.actual=on
            })).toggleStyle(.switch).tint(actualColor).foregroundStyle(actualColor)
                .help("Show actual scoring in orange. Enables live updates for unfinished games.")
            if !g.final {
                Toggle("Live updates",isOn:$s.live).toggleStyle(.switch).tint(lime).padding(.trailing,10)
            }
            if g.final {Text("Final   "+String(g.a!)+" – "+String(g.h!)).font(.headline)}
            else if s.book.contains(where:{$0.id==f.id}) {Label("Saved",systemImage:"checkmark.circle.fill").foregroundStyle(lime)}
            else if (g.start ?? .distantPast)>Date() {
                Button("Save forecast"){s.save(f)}.controlSize(.large).buttonStyle(.borderedProminent).tint(lime).foregroundStyle(.black)
            } else {Text("Kickoff passed").foregroundStyle(dim)}
        }
    }
    var score:some View {
        VStack(spacing:9){
            HStack {
                side(g.away,1-f.win,sky)
                Spacer()
                VStack {
                    Text("PROJECTED SCORE").tagStyle()
                    Text(String(Int(f.away.rounded()))+"  –  "+String(Int(f.home.rounded()))).font(.system(size:32,weight:.bold,design:.rounded))
                }
                Spacer()
                side(g.home,f.win,lime)
            }
            if let actualScore {Text(actualScore).font(.headline.monospacedDigit()).foregroundStyle(actualColor)}
            GeometryReader{geo in
                ZStack(alignment:.leading){Rectangle().fill(lime);Rectangle().fill(sky).frame(width:geo.size.width*(1-f.win))}
            }.frame(height:8).clipShape(Capsule())
            HStack {
                Text("Win probability")
                Spacer()
                Text("Model total  "+one(f.sum)+"     •     Home margin  "+String(format:"%+.1f",f.diff))
            }.foregroundStyle(dim)
        }.frame(maxHeight:.infinity).tile()
    }
    var marketsView:some View {
        VStack(spacing:8) {
            HStack {Text("MARKET").frame(width:70,alignment:.leading);Text("MODEL PICK");Spacer();Text("CHANCE");Text("RESULT").frame(width:62,alignment:.trailing)}.tagStyle()
            ForEach(0..<3,id:\.self){m in
                Divider()
                HStack {
                    Text(markets[m]).frame(width:70,alignment:.leading)
                    Text(f.pick(m)).fontWeight(.semibold)
                    Spacer()
                    if let p = f.probability(m){Text(pct(max(p,1-p))).monospacedDigit().foregroundStyle(lime)}
                    Text(grade(f,g,m)).frame(width:62,alignment:.trailing).foregroundStyle(dim)
                }
            }
        }.frame(maxHeight:.infinity).tile()
    }
    func side(_ name:String,_ p:Double,_ color:Color)->some View {
        VStack {Text(name).font(.system(size:27,weight:.heavy,design:.rounded));Text(pct(p)).font(.title3.bold())}.foregroundStyle(color).frame(width:86)
    }
}
func grade(_ f:Forecast,_ g:Game,_ m:Int)->String {
    guard let p = f.probability(m),p != 0.5,let v = f.outcome(m,g) else{return "—"}
    return v==0 ? "Push" : ((v>0)==(p>0.5) ? "Win":"Loss")
}
struct Distribution:View {
    let sim:Simulation
    var body:some View {
        HStack(spacing:26){
            VStack(alignment:.leading,spacing:10){
                Text("Combined points").font(.headline)
                Text("100,000 score simulations").foregroundStyle(dim)
                HStack(alignment:.bottom,spacing:3){
                    ForEach(0..<25,id:\.self){i in
                        bar(i)
                    }
                }
                HStack {Text("0");Spacer();Text("48");Spacer();Text("96+")}.font(.caption).foregroundStyle(dim)
            }
            Divider()
            VStack(spacing:15){
                row("Both score 20+",sim.both)
                row("50+ total points",sim.high)
                row("Within 7 points",sim.close)
            }.frame(width:215)
        }.tile()
    }
    func bar(_ i:Int)->some View {
        let height = 76.0 * Double(sim.bins[i]) / Double(sim.bins.max() ?? 1)
        let label = i==24 ? "96+" : "\(i*4)–\(i*4+3)"
        return RoundedRectangle(cornerRadius:2).fill(i>=12 ? lime : sky)
            .frame(height:CGFloat(max(2.0,height))).help(label+" points  "+pct(Double(sim.bins[i])/100000))
    }
    func row(_ label:String,_ count:Int)->some View {HStack{Text(label);Spacer();Text(pct(Double(count)/100000)).bold().foregroundStyle(lime)}}
}
