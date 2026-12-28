import SwiftUI

struct PressureDelta:Codable {
    let frequency,cost:Double
    var points:Double {frequency+cost}
    static func build(_ rows:[Forecast],_ plays:PlayArchive,seed:[String:[Double]])->[String:Self] {
        var histories=[String:[String]](),result=[String:Self]()
        func profile(_ team:String)->[Double]? {
            guard let ids=histories[team],ids.count==12 else{return nil}
            var made=[0.0,0,0],allowed=made
            for id in ids {
                let sides=id.split(separator:"_").suffix(2).map(String.init)
                guard let other=sides.first(where:{$0 != team}) else{return nil}
                func totals(_ t:String)->[Double]? {plays[id]?.pressure?[t] ?? seed[id+"|"+t]}
                guard let a=totals(team),let b=totals(other),a.count==3,b.count==3,a[0]>0,b[0]>0 else{return nil}
                for i in 0..<3 {allowed[i]+=a[i];made[i]+=b[i]}
            }
            return [allowed[2]/max(1,allowed[1]),made[2]/max(1,made[1]),allowed[1]/allowed[0],made[1]/made[0]]
        }
        for f in rows where f.game.year>=2022 {
            let g=f.game
            if g.year>=2023,g.week<=18,let h=profile(g.home),let a=profile(g.away) {
                let cost=0.6742014331576262*(h[0]-a[0])+0.9067589243834712*(h[1]-a[1])
                let frequency = -5.944416692299818*(h[2]-a[2])-2.958315156223847*(h[3]-a[3])
                result[g.id]=Self(frequency:frequency,cost:cost)
            }
            if g.final {
                for team in [g.home,g.away] {
                    histories[team,default:[]].append(g.id)
                    if histories[team]!.count>12 {histories[team]!.removeFirst()}
                }
            }
        }
        return result
    }
}
extension Forecast {
    func withTrial(_ delta:PressureDelta?)->Self {
        var copy=self
        let change=(delta?.points ?? 0)-(trial?.points ?? 0)
        copy.diff+=change
        if let raw=original {copy.original=raw+change}
        copy.trial=delta
        return copy
    }
}
extension Store {
    func rebuildTrials(){
        let url=Bundle.main.url(forResource:"pressure",withExtension:"json") ?? URL(fileURLWithPath:"pressure.json")
        let seed=(try? JSONDecoder().decode([String:[Double]].self,from:Data(contentsOf:url))) ?? [:]
        trials=PressureDelta.build(bank.rows[.all] ?? [],plays,seed:seed)
    }
    func applyTrial(_ f:Forecast)->Forecast {experimental ? f.withTrial(trials[f.id]):f}
}
let trialColor=Color(red:0.79,green:0.68,blue:1)
struct TrialCard:View {
    let f:Forecast
    var body:some View {
        VStack(alignment:.leading,spacing:7){
            HStack{
                Label("Experimental adjustments",systemImage:"flask.fill").bold().foregroundStyle(trialColor)
                Spacer()
                if f.trial != nil {
                    let p=f.withTrial(nil).win
                    Text(f.game.home+" win   "+pct(p)+"  →  "+pct(f.win)).bold()
                    Text(String(format:"%+.2f pp",(f.win-p)*100)).foregroundStyle(trialColor)
                }
            }
            if let d=f.trial {
                Text(String(format:"Home margin   %+.2f pts     •     Hit / sack rate   %+.2f     •     Impact per play   %+.2f",d.points,d.frequency,d.cost))
                Text("Previous 12 games per team. The projected total stays fixed. Gold still requires the original models to qualify.").font(.caption).foregroundStyle(dim)
            } else {
                Text(f.game.year<2023 || f.game.week>18 ? "Unchanged. Available for regular seasons from 2023." : "Unchanged. Both teams need 12 prior game logs. Try Update scoring data.").foregroundStyle(dim)
            }
        }.monospacedDigit().tile()
    }
}
struct TrialAudit:View {
    @EnvironmentObject var s:Store
    var body:some View {
        let rows=s.all.filter{$0.game.year==s.year && $0.game.final && s.trials[$0.id] != nil && $0.game.margin != 0}.map{$0.adjusted(s.useRef)}
        VStack(alignment:.leading,spacing:7) {
            Label("Experimental adjustments  •  "+String(s.year),systemImage:"flask.fill").foregroundStyle(trialColor).bold()
            if rows.isEmpty {Text("No eligible completed games. Regular season from 2023 only.")}
            else {
                let alt=rows.map{s.applyTrial($0)}
                ForEach([false,true],id:\.self){on in
                    let w=Stats(on ? alt:rows,0)
                    HStack {
                        Text(on ? "On":"Off"); Spacer()
                        Text("\(w.won) of \(w.n) correct").frame(width:160,alignment:.trailing)
                        Text(w.rate).bold().frame(width:75,alignment:.trailing)
                        Text(w.n>0 ? String(format:"Brier  %.5f",w.error/Double(w.n)):"—").frame(width:140,alignment:.trailing)
                    }
                }
                Text("Eligible games only. Ties and passes excluded. Lower Brier is better.").font(.caption).foregroundStyle(dim)
            }
        }.monospacedDigit().tile()
    }
}
