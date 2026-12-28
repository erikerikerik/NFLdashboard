import SwiftUI

let gold = Color(red:1,green:0.79,blue:0.31)

extension ForecastBank {
    // Evaluate only pregame forecasts. The final score is used for grading separately.
    func goldPick(_ displayed:Forecast,refs:Bool)->Bool {
        let g=displayed.game
        guard g.week <= (g.year >= 2021 ? 18:17),g.year >= 2001,
              let full=find(g.id,.all),let recent=find(g.id,.three),let adaptive=find(g.id,.adaptive) else{return false}
        let home=displayed.win>0.5,qb=displayed.qb
        func confidence(_ p:Double)->Double {home ? p:1-p}
        return [displayed.win,displayed.withTrial(nil).win,full.adjusted(refs).withQB(qb).win,recent.adjusted(refs).withQB(qb).win].allSatisfy{confidence($0)>=0.70}
            && confidence(adaptive.adjusted(refs).withQB(qb).win)>0.5
    }
}
struct EmberBorder:View {
    let id:String
    let printing:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var start:Date?
    var body:some View {
        ZStack {
            let shape=RoundedRectangle(cornerRadius:16,style:.continuous)
            shape.stroke(gold.opacity(0.45),lineWidth:4).blur(radius:4)
            shape.stroke(LinearGradient(colors:[gold,.yellow.opacity(0.74),Color(red:0.97,green:0.53,blue:0.09),gold],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1.6)
            if !printing && !reduced {
                TimelineView(.animation(minimumInterval:1/30)){clock in
                    let elapsed=start.map{clock.date.timeIntervalSince($0)} ?? 5
                    Canvas {ctx,size in
                        let path=shape.path(in:CGRect(origin:.zero,size:size))
                        func dot(_ t:Double,_ radius:Double,_ strength:Double,_ dx:Double=0,_ dy:Double=0){
                            let fraction=t-floor(t)
                            guard let pt=path.trimmedPath(from:0,to:max(0.0001,fraction)).currentPoint else{return}
                            let x=pt.x+dx,y=pt.y+dy
                            let light=Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius))
                            ctx.fill(light,with:.color(gold.opacity(strength)))
                            if radius>1.4 {
                                let core=Path(ellipseIn:CGRect(x:x-radius/2,y:y-radius/2,width:radius,height:radius))
                                ctx.fill(core,with:.color(.white.opacity(strength)))
                            }
                        }
                        let t=clock.date.timeIntervalSinceReferenceDate
                        for i in 0..<14 {
                            let n=Double(i), pulse=pow((1+sin(t*2.4+n*4.3))/2,4)
                            dot(n/14+0.008*sin(t*0.7+n),1+1.4*pulse,0.19+0.8*pulse)
                        }
                        if elapsed>=0 && elapsed<2.45 {
                            let head=elapsed/1.9
                            for i in 0...85 {
                                let n=Double(i),age=n/85,p=head-age*0.285
                                if p<0 || p>1 {continue}
                                dot(p,3.6*(1-age)+0.5,1-age)
                                dot(p,1.8*(1-age)+0.4,1-age,age*11*sin(n*47),age*11*cos(n*71))
                            }
                        }
                    }
                }
                .onAppear {
                    let key="goldSeen."+id
                    if !UserDefaults.standard.bool(forKey:key) {
                        start=Date()
                        UserDefaults.standard.set(true,forKey:key)
                    }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
struct GoldAudit:View {
    @EnvironmentObject var s:Store
    let start,end:Int
    var body:some View {
        let graded=s.all.filter{g in
            (start...end).contains(g.game.year) && g.game.final && g.game.margin != 0 && g.game.week <= (g.game.year>=2021 ? 18:17)
        }.map{s.applyTrial(s.tuned($0))}
        let strong=graded.filter{max($0.win,1-$0.win)>=0.70}
        let selected=strong.filter{s.bank.goldPick($0,refs:s.useRef)}
        VStack(alignment:.leading,spacing:7){
            Label("Gold matchups   •   "+String(start)+(start==end ? "":"–"+String(end)),systemImage:"sparkles").foregroundStyle(gold).bold()
            row("Gold",selected,graded.count)
            row("Any pick at 70% or higher",strong,graded.count)
            Text("Regular season • Ties excluded • Uses the selected history, quarterback and referee settings. Gold requires the selected, 3-season and full estimates to back the same team at 70% or more, with Adaptive favoring it too.").font(.caption).foregroundStyle(dim)
        }.tile()
    }
    func row(_ label:String,_ games:[Forecast],_ total:Int)->some View {
        let stats=Stats(games,0)
        return HStack{
            Text(label);Spacer()
            Text("\(stats.won) of \(stats.n) correct").frame(width:150,alignment:.trailing)
            Text(stats.rate).bold().frame(width:70,alignment:.trailing)
            Text(total>0 ? pct(Double(stats.n)/Double(total))+" flagged":"—").frame(width:115,alignment:.trailing)
        }.monospacedDigit()
    }
}

struct MatchupCard:View {
    let f:Forecast
    let actualScore:String?
    let highlight,printing:Bool
    var g:Game {f.game}
    var body:some View {
        return VStack(spacing:9){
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
            if highlight {
                Label(f.pick(0)+"   •   70%+ in full and 3-season forecasts   •   Adaptive agrees",systemImage:"sparkles")
                    .font(.caption.bold()).foregroundStyle(gold).multilineTextAlignment(.center)
            }
            if let actualScore {Text(actualScore).font(.headline.monospacedDigit()).foregroundStyle(actualColor)}
            GeometryReader{geo in
                ZStack(alignment:.leading){Rectangle().fill(lime);Rectangle().fill(sky).frame(width:geo.size.width*(1-f.win))}
            }.frame(height:8).clipShape(Capsule())
            if let m=f.market {
                HStack {
                    Text("Betting market").bold()
                    Text(g.away+"  "+pct(1-m)).foregroundStyle(sky)
                    Text(g.home+"  "+pct(m)).foregroundStyle(lime)
                    Spacer()
                    Text(String(format:"Model differs by %.1f pp",abs(f.win-m)*100)).foregroundStyle(dim)
                }.monospacedDigit()
            }
            HStack {
                Text("Win probability")
                Spacer()
                Text("Model total  "+one(f.sum)+"     •     Home margin  "+String(format:"%+.1f",f.diff))
            }.foregroundStyle(dim)
        }.frame(maxHeight:.infinity).tile()
        .overlay {if highlight {EmberBorder(id:g.id,printing:printing).id(g.id)}}
    }
    func side(_ name:String,_ p:Double,_ color:Color)->some View {
        VStack {Text(name).font(.system(size:27,weight:.heavy,design:.rounded));Text(pct(p)).font(.title3.bold())}.foregroundStyle(color).frame(width:86)
    }
}
