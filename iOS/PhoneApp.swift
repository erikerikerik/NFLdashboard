import SwiftUI

let night=Color(red:0.065,green:0.079,blue:0.098)

@main struct FieldlinePhone:App {
    @StateObject private var s=Store()
    var body:some Scene {
        WindowGroup {
            PhoneRoot().environmentObject(s).preferredColorScheme(.dark).tint(lime)
        }
    }
}
struct PhoneRoot:View {
    @EnvironmentObject var s:Store
    @Environment(\.scenePhase) private var phase
    @AppStorage("lastRefresh") private var last=0.0
    @State private var tab=0
    @State private var path=[String]()
    var body:some View {
        TabView(selection:$tab) {
            NavigationStack(path:$path) {
                GamesPage(refresh:{await refresh()}).navigationDestination(for:String.self){GamePage(id:$0)}
            }.tabItem{Label("Games",systemImage:"football.fill")}.tag(0)
            NavigationStack {SavedPage()}.tabItem{Label("Saved picks",systemImage:"bookmark.fill")}.tag(1)
        }
        .alert("Fieldline",isPresented:Binding(get:{!s.error.isEmpty},set:{if !$0{s.error=""}})){Button("OK"){s.error=""}} message:{Text(s.error)}
        .task(id:phase){
            // Results and lines go stale in a long-lived beta, so check at most every six hours.
            if phase == .active,Date().timeIntervalSince1970-last>6*3600 {await refresh()}
        }
        #if DEBUG
        .onAppear {
            let shot=UserDefaults.standard.string(forKey:"shot")
            if shot=="saved" {if let f=s.focus {s.save(f)};tab=1}
            if shot=="game",let f=s.focus {path=[f.id]}
        }
        #endif
    }
    func refresh() async {
        guard !s.busy else{return}
        let year=s.year,week=s.week,first=last==0
        await s.refresh()
        guard s.error.isEmpty else{return}
        last=Date().timeIntervalSince1970
        // Store.refresh returns to the next game. Keep the week being viewed.
        if !first {s.year=year;s.week=week}
    }
}
struct GamesPage:View {
    @EnvironmentObject var s:Store
    let refresh:() async->Void
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                weekBar
                ForEach(s.slate){raw in
                    let f=s.preview(raw)
                    NavigationLink(value:f.id){GameRow(f:f,golden:s.bank.goldPick(f,refs:s.useRef))}.buttonStyle(.plain)
                }
                if s.slate.isEmpty {Text("No games loaded. Pull down to update.").foregroundStyle(dim)}
                HStack {
                    Text("Results through "+(s.all.last{$0.game.final}?.game.day ?? "—"))
                    Spacer()
                    if s.busy {ProgressView().controlSize(.small);Text("Updating…")} else {Text("Pull down to update")}
                }.font(.caption).foregroundStyle(dim)
                Text("Projections are experimental. Data by nflverse. Live scores by ESPN.").font(.caption).foregroundStyle(dim)
            }.padding(16)
        }
        .background(night).navigationTitle("Games").refreshable{await refresh()}
    }
    var weekBar:some View {
        HStack {
            Button {step(-1)} label:{Image(systemName:"chevron.left").frame(width:44,height:44)}.disabled(s.week==s.weeks.first).accessibilityLabel("Previous week")
            Spacer()
            Menu {
                Button("Next upcoming game"){s.jump()}
                Picker("Week",selection:$s.week){ForEach(s.weeks,id:\.self){Text("Week \($0)").tag($0)}}
                Picker("Season",selection:Binding(get:{s.year},set:{s.year=$0;s.week=s.weeks.first ?? 1})){
                    ForEach(s.years.prefix(5),id:\.self){Text(String($0)).tag($0)}
                }.pickerStyle(.menu)
            } label:{
                HStack {Text("Week \(s.week)  ·  \(String(s.year))").font(.headline);Image(systemName:"chevron.down").font(.caption.bold())}
            }
            Spacer()
            Button {step(1)} label:{Image(systemName:"chevron.right").frame(width:44,height:44)}.disabled(s.week==s.weeks.last).accessibilityLabel("Next week")
        }.background(panel,in:RoundedRectangle(cornerRadius:14))
    }
    func step(_ n:Int){
        let list=s.weeks
        guard let i=list.firstIndex(of:s.week),list.indices.contains(i+n) else{return}
        s.week=list[i+n]
    }
}
func when(_ g:Game)->String {
    guard let t=g.start else{return g.day}
    return t.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
}
struct WinBar:View {
    let home:Double
    var body:some View {
        GeometryReader{geo in
            ZStack(alignment:.leading){lime;sky.frame(width:geo.size.width*(1-home))}
        }.frame(height:7).clipShape(Capsule()).accessibilityHidden(true)
    }
}
struct GameRow:View {
    let f:Forecast
    let golden:Bool
    var g:Game {f.game}
    var body:some View {
        VStack(spacing:9) {
            HStack {
                Text(when(g)).foregroundStyle(dim)
                Spacer()
                if golden {Label("Gold",systemImage:"sparkles").foregroundStyle(gold).bold()}
                if g.final {Text("Final").bold()}
            }.font(.caption)
            HStack {
                side(g.away,1-f.win,sky,.leading)
                Spacer()
                VStack(spacing:2) {
                    Text(g.final ? "\(g.a ?? 0) – \(g.h ?? 0)" : "\(Int(f.away.rounded())) – \(Int(f.home.rounded()))").font(.title2.bold())
                    Text(g.final ? "Pick: "+f.pick(0)+"  "+grade(f,g,0) : "Projected").font(.caption).foregroundStyle(dim)
                }
                Spacer()
                side(g.home,f.win,lime,.trailing)
            }
            WinBar(home:f.win)
        }.monospacedDigit().padding(14).background(panel,in:RoundedRectangle(cornerRadius:16))
            .overlay{if golden {RoundedRectangle(cornerRadius:16).stroke(gold.opacity(0.7),lineWidth:1.5)}}
            .contentShape(Rectangle()).accessibilityElement(children:.combine)
    }
    func side(_ team:String,_ p:Double,_ color:Color,_ edge:HorizontalAlignment)->some View {
        VStack(alignment:edge,spacing:2){Text(team).font(.title3.bold());Text(pct(p)).font(.subheadline.bold())}.foregroundStyle(color).frame(minWidth:66,alignment:edge == .leading ? .leading:.trailing)
    }
}
struct GamePage:View {
    @EnvironmentObject var s:Store
    let id:String
    @State private var live=false
    @State private var board:LiveGame?
    @State private var failure=""
    var body:some View {
        ScrollView {
            if let raw=s.all.first(where:{$0.id==id}) {
                let f=s.preview(raw)
                VStack(alignment:.leading,spacing:14) {
                    if !f.game.final,(f.game.start ?? .distantFuture)<Date().addingTimeInterval(3600) {liveCard(f)}
                    forecast(f)
                    lines(f)
                    quarterbacks(f)
                    Text("Projections are experimental. They do not include weather or injuries other than the starting quarterback.").font(.caption).foregroundStyle(dim)
                }.padding(16)
                .onAppear{if !f.game.final,let t=f.game.start,t<Date() {live=true}}
                .toolbar{ToolbarItem(placement:.topBarTrailing){save(f)}}
                .navigationTitle(f.game.away+" at "+f.game.home)
            } else {Text("Game unavailable.").padding()}
        }
        .background(night).navigationBarTitleDisplayMode(.inline)
        .task(id:live){await poll()}
    }
    @ViewBuilder func save(_ f:Forecast)->some View {
        if s.book.contains(where:{$0.id==f.id}) {Label("Saved",systemImage:"bookmark.fill").foregroundStyle(lime)}
        else if !f.game.final,(f.game.start ?? .distantPast)>Date() {Button("Save pick"){s.save(f)}.bold()}
    }
    func poll() async {
        guard live,let g=s.all.first(where:{$0.id==id})?.game,!g.final else{return}
        while !Task.isCancelled {
            do {
                let next=try await LiveGame.fetch(g)
                if Task.isCancelled {return}
                board=next;failure=""
                if next.state=="post" {return}
            } catch {
                if Task.isCancelled {return}
                failure=error.localizedDescription
            }
            do {try await Task.sleep(for:.seconds(30))} catch {return}
        }
    }
    func forecast(_ f:Forecast)->some View {
        let g=f.game,golden=s.bank.goldPick(f,refs:s.useRef)
        return VStack(alignment:.leading,spacing:12) {
            HStack {Text(g.final ? "PREGAME FORECAST":"PROJECTED SCORE").tagStyle();Spacer();Text(when(g)).font(.caption).foregroundStyle(dim)}
            HStack {
                team(g.away,1-f.win,sky)
                Spacer()
                Text("\(Int(f.away.rounded())) – \(Int(f.home.rounded()))").font(.system(.largeTitle,design:.rounded).bold()).minimumScaleFactor(0.7).lineLimit(1)
                Spacer()
                team(g.home,f.win,lime)
            }
            WinBar(home:f.win)
            if golden {
                Label("Gold: \(f.pick(0)) is 70%+ in the full and 3-season forecasts, and Adaptive agrees.",systemImage:"sparkles").font(.caption.bold()).foregroundStyle(gold).fixedSize(horizontal:false,vertical:true)
            }
            if let m=f.market {
                Divider()
                HStack {
                    Text("Betting market").bold()
                    Spacer()
                    Text(g.away+" "+pct(1-m)).foregroundStyle(sky)
                    Text(g.home+" "+pct(m)).foregroundStyle(lime)
                }.font(.subheadline)
            }
            if g.final {
                Divider()
                HStack {Text("Final").bold();Spacer();Text("\(g.a ?? 0) – \(g.h ?? 0)").bold();Text(grade(f,g,0))}.foregroundStyle(actualColor)
            }
        }.monospacedDigit().tile().overlay{if golden {EmberBorder(id:g.id,printing:false).id(g.id)}}
    }
    func team(_ name:String,_ p:Double,_ color:Color)->some View {
        VStack {Text(name).font(.title.bold());Text(pct(p)).font(.headline)}.foregroundStyle(color).frame(minWidth:74)
    }
    func lines(_ f:Forecast)->some View {
        VStack(alignment:.leading,spacing:11) {
            Text("MODEL PICKS").tagStyle()
            ForEach(0..<3,id:\.self){m in
                HStack {
                    Text(markets[m]).foregroundStyle(dim)
                    Spacer()
                    Text(f.pick(m)).bold()
                    Text(f.probability(m).map{pct(max($0,1-$0))} ?? "—").foregroundStyle(m==0 ? lime:dim).frame(minWidth:62,alignment:.trailing)
                    if f.game.final {Text(grade(f,f.game,m)).foregroundStyle(actualColor).frame(minWidth:44,alignment:.trailing)}
                }
            }
            Text("Spread and total are context only. Those picks have hit about 50% in replay.").font(.caption).foregroundStyle(dim)
        }.monospacedDigit().tile()
    }
    func liveCard(_ f:Forecast)->some View {
        let g=f.game
        return VStack(alignment:.leading,spacing:11) {
            Toggle(isOn:$live){Label("Live updates",systemImage:"antenna.radiowaves.left.and.right").font(.headline)}.tint(lime)
            if live {
                if !failure.isEmpty {Text("Updates paused. \(failure) Retrying in 30 seconds.").foregroundStyle(.orange)}
                if let l=board {
                    HStack {
                        if l.state != "pre" {
                            Text("\(g.away) \(l.away)").foregroundStyle(sky)
                            Text("\(g.home) \(l.home)").foregroundStyle(lime)
                            Spacer()
                        }
                        Text(l.phase).foregroundStyle(l.state=="pre" ? dim:.white)
                    }.font(l.state=="pre" ? .body:.title2.bold())
                    if l.state=="in",let ball=l.possession {Text("\(ball) ball  \(l.situation)").font(.subheadline).foregroundStyle(dim)}
                    if l.canProject && failure.isEmpty {
                        let e=LiveEstimate(f,l)
                        Divider()
                        row("Projected score","\(one(e.projectedAway)) – \(one(e.projectedHome))")
                        row("\(g.away) leads after Q4",pct(e.awayWin),sky)
                        row("\(g.home) leads after Q4",pct(e.homeWin),lime)
                        row("Tied after Q4",pct(e.tied),dim)
                    } else if l.state=="in" {Text("Regulation is over. Showing the score only.").foregroundStyle(dim)}
                    Text("ESPN, checked \(l.checked.formatted(date:.omitted,time:.standard)). Scores may be delayed.").font(.caption).foregroundStyle(dim)
                } else if failure.isEmpty {HStack{ProgressView();Text("Checking ESPN…")}}
            }
        }.monospacedDigit().tile()
    }
    func row(_ label:String,_ value:String,_ color:Color = .white)->some View {
        HStack {Text(label);Spacer();Text(value).bold().foregroundStyle(color)}
    }
    func quarterbacks(_ f:Forecast)->some View {
        let g=f.game,d=s.qbs.deltas[g.id]
        return VStack(alignment:.leading,spacing:12) {
            Toggle(isOn:$s.useQB){Text("Starting quarterbacks").font(.headline)}.tint(lime)
            starter(g,g.away,d?.awayName,d?.away ?? 0,sky)
            Divider()
            starter(g,g.home,d?.homeName,d?.home ?? 0,lime)
            Text(g.final ? "Points compare each starter with his team’s previous 10 starts." : "Points compare each starter with his team’s last 10 starts. Tap Change if a different quarterback will start.").font(.caption).foregroundStyle(dim)
        }.monospacedDigit().tile()
    }
    func starter(_ g:Game,_ team:String,_ name:String?,_ points:Double,_ color:Color)->some View {
        HStack {
            Text(team).bold().foregroundStyle(color).frame(minWidth:40,alignment:.leading)
            VStack(alignment:.leading,spacing:2) {
                Text(name ?? "No starter listed")
                Text((name==nil ? "Unchanged":String(format:"%+.1f points",points))+(!g.final && s.qbOverrides[g.id+"|"+team] != nil ? ", your choice":"")).font(.caption).foregroundStyle(dim)
            }
            Spacer()
            if !g.final {
                Menu("Change") {
                    Button("Use listed starter"){s.setQB(nil,team,g)}
                    Button("First-time starter"){s.setQB(QuarterbackBook.unknown,team,g)}
                    Divider()
                    ForEach(s.qbs.options(team,since:g.year-1),id:\.id){q in Button(q.name){s.setQB(q.id,team,g)}}
                    Menu("Other teams") {
                        ForEach(s.qbs.options(nil,since:g.year-2),id:\.id){q in Button(q.name){s.setQB(q.id,team,g)}}
                    }
                }.frame(minHeight:44)
            }
        }
    }
}
struct SavedPage:View {
    @EnvironmentObject var s:Store
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                if s.book.isEmpty {
                    ContentUnavailableView("No picks saved",systemImage:"bookmark",description:Text("Open an upcoming game and tap Save pick. It is graded after the final score arrives."))
                } else {
                    let results=s.book.map{e in grade(e.f,game(e),0)}
                    Text("Winners: \(results.filter{$0=="Win"}.count) right, \(results.filter{$0=="Loss"}.count) wrong").font(.headline)
                    ForEach(s.book){card($0)}
                }
                Text("Saved on this iPhone only. Picks do not sync with the Mac app.").font(.caption).foregroundStyle(dim)
            }.padding(16).frame(maxWidth:.infinity,alignment:.leading)
        }.background(night).navigationTitle("Saved picks")
    }
    func game(_ e:Entry)->Game {s.all.first{$0.id==e.id}?.game ?? e.f.game}
    func card(_ e:Entry)->some View {
        let g=game(e)
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(g.away+" at "+g.home).font(.headline)
                Spacer()
                Text(g.final ? "Final \(g.a ?? 0) – \(g.h ?? 0)" : when(g)).font(.subheadline).foregroundStyle(g.final ? actualColor:dim)
            }
            ForEach(0..<3,id:\.self){m in
                HStack {
                    Text(markets[m]).foregroundStyle(dim)
                    Spacer()
                    Text(e.f.pick(m)).bold()
                    Text(e.f.probability(m).map{pct(max($0,1-$0))} ?? "—").frame(minWidth:62,alignment:.trailing)
                    Text(g.final ? grade(e.f,g,m):"Open").foregroundStyle(lime).frame(minWidth:44,alignment:.trailing)
                }.font(.subheadline)
            }
            Text("Saved "+e.stamp.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(dim)
        }.monospacedDigit().tile()
    }
}
