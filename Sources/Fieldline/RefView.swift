import SwiftUI
struct RefView:View {
    @EnvironmentObject var s:Store
    let f:Forecast
    var printing = false
    var g:Game { f.game }
    var body:some View {
        VStack(alignment:.leading,spacing:8){
            HStack {
                Label(g.referee ?? "Referee pending",systemImage:"person.badge.shield.checkmark").font(.headline)
                if printing {Spacer();Text(s.useRef ? "Referee adjustment on" : "Referee adjustment off").foregroundStyle(lime)} else {
                if !g.final {
                    Menu("Change") {
                        Button("Use published assignment"){assign(nil)}
                        ForEach(s.names,id:\.self){name in Button(name){assign(name)}}
                    }.fixedSize()
                }
                Link("Check assignments",destination:URL(string:"https://www.footballzebras.com/?s=week+\(g.week)+referee+assignments+\(g.year)")!)
                Spacer()
                Toggle("Referee adjustment",isOn:$s.useRef).toggleStyle(.switch).tint(lime)
            }
            }
            if let r = f.record {
                let record = "\(r.wins)–\(r.count-r.wins-r.ties)–\(r.ties)"
                Text("Prior home W–L–T   "+record+"     •     "+(g.neutral ? "Neutral site" : r.count<20 ? "Needs 20 games" : String(format:"Home margin  %+.2f pts",f.offset))).foregroundStyle(dim)
                HStack{
                    Text(g.home+" win chance")
                    Text("Off  "+pct(f.adjusted(false).win)).foregroundStyle(s.useRef ? dim : lime)
                    Text("On  "+pct(f.adjusted(true).win)).foregroundStyle(s.useRef ? lime : dim)
                    Spacer()
                    Text(s.overrides[g.id] != nil && !g.final ? "Manual selection" : (published[g.id]==g.referee ? "Football Zebras" : "nflverse")).foregroundStyle(dim)
                }
            } else {Text("No assignment available. Forecast unchanged.").foregroundStyle(dim)}
        }.tile()
    }
    func assign(_ name:String?){
        s.overrides[g.id]=name
        UserDefaults.standard.set(s.overrides,forKey:"assignments")
    }
}
