import SwiftUI
private let sites = ["ARI":"33.528,-112.263","ATL":"33.755,-84.401","BAL":"39.278,-76.623","BUF":"42.774,-78.789","CAR":"35.226,-80.853","CHI":"41.862,-87.617","CIN":"39.095,-84.516","CLE":"41.506,-81.700","DAL":"32.748,-97.093","DEN":"39.744,-105.020","DET":"42.340,-83.046","GB":"44.501,-88.062","HOU":"29.685,-95.411","IND":"39.760,-86.164","JAX":"30.324,-81.638","KC":"39.049,-94.484","LA":"33.953,-118.339","LAC":"33.953,-118.339","LV":"36.091,-115.183","MIA":"25.958,-80.239","MIN":"44.974,-93.258","NE":"42.091,-71.264","NO":"29.951,-90.081","NYG":"40.814,-74.075","NYJ":"40.814,-74.075","PHI":"39.901,-75.168","PIT":"40.447,-80.016","SEA":"47.595,-122.332","SF":"37.403,-121.970","TB":"27.976,-82.503","TEN":"36.166,-86.771","WAS":"38.908,-76.865"]
struct Conditions:View {
    let g:Game
    @Binding var weather:String
    @Binding var injuries:String
    @Binding var expanded:Bool
    var printing = false
    @State var busy = false
    var kc:Bool {g.id=="2026_16_SF_KC"}
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack{
                Label("Game conditions",systemImage:"cloud.sun").font(.headline)
                Spacer()
                if !printing {
                Link("NFL injury report",destination:URL(string:"https://www.nfl.com/injuries/league/\(g.year)/REG\(g.week)")!)
                Button(busy ? "Checking…" : "Check injuries & weather"){
                    Task {
                        busy = true
                        async let w = forecast(g)
                        async let i = injuryReport(g)
                        weather = await w
                        injuries = await i
                        busy = false
                    }
                }.disabled(busy)
                }
            }
            if !weather.isEmpty { Text(weather).foregroundStyle(sky) }
            if kc {
                if weather.isEmpty {Text("Arrowhead  ·  47°F  ·  NNW 1 mph  ·  0% rain or snow  ·  Dec 27 morning forecast").foregroundStyle(sky)}
                ReportSection(title:"Official team report  ·  Dec 25  ·  6 out, 3 questionable",expanded:$expanded,printing:printing){
                    VStack(alignment:.leading,spacing:7){
                        Text("SF out   Mike Evans, Deommodore Lenoir, Dominick Puni, Deebo Samuel")
                        Text("KC out   Felix Anudike-Uzomah, Omarr Norman-Lott")
                        Text("Questionable, limited Friday   SF Dre Greenlaw, Isaac Guerendo  ·  KC Creed Humphrey")
                        Text("Limited Friday, no game designation   SF Mac Jones, Siran Neal, Upton Stout  ·  KC L’Jarius Sneed")
                        Text("Full Friday, no game designation   KC Patrick Mahomes, Rashee Rice  ·  SF Christian McCaffrey, Fred Warner")
                        if !printing {Link("Full Chiefs and 49ers report",destination:URL(string:"https://www.chiefs.com/news/week-16-injury-report-49ers-vs-chiefs-2026")!)}
                    }.padding(.vertical,5).frame(maxWidth:.infinity,alignment:.leading)
                }
            }
            if !injuries.isEmpty {if printing {Text(injuries).fixedSize(horizontal:false,vertical:true)} else {Text(injuries).textSelection(.enabled)}}
            if printing && !kc && injuries.isEmpty && weather.isEmpty {Text("Weather and injuries not loaded").foregroundStyle(dim)}
            Text("Context only. Practice limits do not establish game-day availability.").font(.caption).foregroundStyle(dim)
        }.tile()
    }
}
func fetchJSON(_ url:String) async throws -> [String:Any] {
    guard let link = URL(string:url) else {throw URLError(.badURL)}
    let (data,response) = try await URLSession.shared.data(for:URLRequest(url:link,timeoutInterval:12))
    guard (response as? HTTPURLResponse)?.statusCode==200,let json = try JSONSerialization.jsonObject(with:data) as? [String:Any] else {throw URLError(.badServerResponse)}
    return json
}
func forecast(_ game:Game) async ->String {
    guard !game.neutral,let pos = sites[game.home],let t = game.start else{return "Venue or kickoff unconfirmed."}
    if game.roof=="dome" || game.roof=="closed" {return "Indoor game  ·  No outdoor exposure expected"}
    guard t.timeIntervalSinceNow > -14400,t.timeIntervalSinceNow<15*86400 else{return "Outside the weather forecast window."}
    let pair = pos.components(separatedBy:",")
    let url = "https://api.open-meteo.com/v1/forecast?latitude="+pair[0]+"&longitude="+pair[1]+"&hourly=temperature_2m,wind_speed_10m,wind_gusts_10m,precipitation_probability&temperature_unit=fahrenheit&wind_speed_unit=mph&timeformat=unixtime&forecast_days=16"
    if let h = try? await fetchJSON(url)["hourly"] as? [String:Any],let times = h["time"] as? [Int],let i = times.firstIndex(of:Int(t.timeIntervalSince1970)/3600*3600) {
        func v(_ key:String)->String {
            guard let a = h[key] as? [Any],a.indices.contains(i),let n = a[i] as? NSNumber else{return "—"}
            return String(format:"%.0f",n.doubleValue)
        }
        return "Open-Meteo  ·  Kickoff hour  ·  \(v("temperature_2m"))°F  ·  Wind \(v("wind_speed_10m")) mph  ·  Gusts \(v("wind_gusts_10m")) mph  ·  Precip. \(v("precipitation_probability"))%"
    }
    return "Live weather unavailable."
}
func injuryReport(_ g:Game) async ->String {
    guard let start = g.start, start.timeIntervalSinceNow >= -14400,start.timeIntervalSinceNow<7*86400 else{return "Check current injuries during game week."}
    guard let clubs = try? await fetchJSON("https://site.api.espn.com/apis/site/v2/sports/football/nfl/injuries")["injuries"] as? [[String:Any]] else{return "ESPN unavailable. See the NFL report above."}
    var lines = ["ESPN team injuries  ·  Current roster, including reserves  ·  "+Date().formatted()]
    for team in [g.away,g.home] {
        let name = team=="WAS" ? "Commanders" : teams[team] ?? team
        guard let club = clubs.first(where:{($0["displayName"] as? String ?? "").hasSuffix(name)}),let entries = club["injuries"] as? [[String:Any]] else{lines.append(team+"  ·  No report returned");continue}
        var groups = [String:[String]]()
        for entry in entries {
            guard let person = entry["athlete"] as? [String:Any],let player = person["displayName"] as? String else{continue}
            let status = entry["status"] as? String ?? "Unspecified"
            let details = entry["details"] as? [String:Any]
            let part = details?["type"] as? String ?? ""
            groups[status,default:[]].append(player+(part.isEmpty ? "" : " ("+part+")"))
        }
        if groups.isEmpty {lines.append(team+"  ·  No player data returned")}
        for k in groups.keys.sorted(){lines.append(team+"  ·  "+k+"   "+groups[k]!.joined(separator:", "))}
    }
    return lines.joined(separator:"\n")
}
