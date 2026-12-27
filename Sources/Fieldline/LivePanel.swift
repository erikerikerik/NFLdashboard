import SwiftUI
struct LivePanel:View {
    let f:Forecast
    @Binding var last:LiveGame?
    @Binding var failure:String
    @State private var busy = false
    @State private var refresh = 0
    var printing = false
    var g:Game {f.game}
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Image(systemName:"antenna.radiowaves.left.and.right").foregroundStyle(lime)
                Text("Live scoreboard").font(.headline)
                Spacer()
                if let l = last {Text("Checked "+l.checked.formatted(date:.omitted,time:.standard)).foregroundStyle(dim)}
                if busy {ProgressView().controlSize(.small)}
                if !printing {Button("Refresh now"){refresh+=1}.disabled(busy)}
            }
            if !failure.isEmpty {
                Text("Updates paused  ·  "+failure+" Retrying in 30 seconds.").foregroundStyle(.orange)
            }
            if let l = last {
                if l.state=="pre" {Text("Waiting for kickoff  ·  "+l.phase)}
                else {
                    HStack(spacing:16) {
                        Text(g.away+"  "+String(l.away)).foregroundStyle(sky)
                        Text(g.home+"  "+String(l.home)).foregroundStyle(lime)
                        Text(l.phase)
                        Spacer()
                        if l.state=="in",let ball = l.possession {Text(ball+" ball  "+l.situation).font(.callout).foregroundStyle(dim)}
                    }.font(.title2.bold()).monospacedDigit()
                    if l.canProject && failure.isEmpty {
                        estimates(LiveEstimate(f,l))
                    } else if l.state=="post" {
                        Text("Final score received. Refresh NFL data to grade saved picks once nflverse posts results.")
                    } else if !l.canProject {
                        Text("Regulation complete. Tracking the scoreboard only.")
                    } else {Text("Last known score. Forecast hidden until the feed recovers.").foregroundStyle(.orange)}
                }
            } else if failure.isEmpty {Text("Checking ESPN…")}
            Text(printing ? "ESPN  ·  Snapshot at export time. Scores may be delayed." : "ESPN  ·  Checks every 30 seconds until final while viewing this game. Scores may be delayed.").font(.caption).foregroundStyle(dim)
        }.tile().task(id:refresh){
            guard !printing else{return}
            while !Task.isCancelled {
                busy = true
                do {
                    let l = try await LiveGame.fetch(g)
                    guard !Task.isCancelled else{return}
                    last = l;failure = "";busy = false
                    if l.state=="post" {return}
                } catch {
                    guard !Task.isCancelled else{return}
                    failure = error.localizedDescription;busy = false
                }
                do {try await Task.sleep(for:.seconds(30))} catch {return}
            }
        }
    }
    func estimates(_ e:LiveEstimate)->some View {
        VStack(alignment:.leading,spacing:9) {
            Divider()
            HStack {
                Text("Projected regulation score").bold()
                Spacer()
                Text(g.away+" "+one(e.projectedAway)+"    –    "+g.home+" "+one(e.projectedHome)).bold()
            }
            line("Lead after Q4",g.away,e.awayWin,g.home,e.homeWin,"Tie",e.tied)
            line("Next TD or FG",g.away,e.awayNext,g.home,e.homeNext,"None",e.noMore)
            if let spread = g.spread {
                line("Home "+String(format:"%+.1f",-spread),g.away,max(0,1-e.cover-e.spreadPush),g.home,e.cover,"Push",e.spreadPush)
            }
            if let total = g.total {
                line("Total "+one(total),"Under",max(0,1-e.over-e.totalPush),"Over",e.over,"Push",e.totalPush)
            }
            Text("Score and time update these estimates. Original lines, regulation only. Possession is shown for context.").font(.caption).foregroundStyle(dim)
        }
    }
    func line(_ label:String,_ a:String,_ p:Double,_ b:String,_ q:Double,_ c:String,_ r:Double)->some View {
        HStack {
            Text(label).frame(width:140,alignment:.leading)
            Text(a+"  "+pct(p)).foregroundStyle(sky).frame(maxWidth:.infinity)
            Text(b+"  "+pct(q)).foregroundStyle(lime).frame(maxWidth:.infinity)
            Text(c+"  "+pct(r)).foregroundStyle(dim).frame(width:110,alignment:.trailing)
        }.monospacedDigit()
    }
}
