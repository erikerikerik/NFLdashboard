import SwiftUI

let actualColor = Color(red:1,green:0.60,blue:0.20)
enum ActualFeed {
    typealias Obj = [String:Any]
    static func fetch(_ l:LiveGame,_ game:Game)async throws->[ScorePlay] {
        guard let id = l.eventID, !id.isEmpty,id.allSatisfy({$0.isNumber}),
              let url = URL(string:"https://site.api.espn.com/apis/site/v2/sports/football/nfl/summary?event="+id) else {throw URLError(.badURL)}
        let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12))
        guard (response as? HTTPURLResponse)?.statusCode==200 else {throw URLError(.badServerResponse)}
        return try parse(data,l,game)
    }
    static func parse(_ data:Data,_ l:LiveGame,_ game:Game)throws->[ScorePlay] {
        let root = try JSONSerialization.jsonObject(with:data) as? Obj
        guard let plays = root?["scoringPlays"] as? [Obj] else {throw PlayError.bad("Scoring plays pending")}
        var result = [ScorePlay]()
        var seen = Set<String>()
        for play in plays {
            if let id = play["id"] as? String,!seen.insert(id).inserted {continue}
            let info = play["type"] as? Obj
            let title = (info?["text"] as? String ?? "").lowercased()
            let label = (info?["abbreviation"] as? String ?? "").uppercased()
            let desc = play["text"] as? String ?? ""
            let kind:String
            if title.contains("touchdown") || label=="TD" || label.hasSuffix("TD") {kind="TD"}
            else if title.contains("field goal") || label=="FG" {kind="FG"}
            else if title.contains("safety") || label=="SF" {kind="Safety"}
            else if title.contains("extra point") || title.contains("conversion") || label=="XP" || label=="PAT" {continue}
            else {throw PlayError.bad("Unknown scoring play")}
            guard let period = play["period"] as? Obj,let q = period["number"] as? Int,q>0 else {throw PlayError.bad("Missing quarter")}
            if q>4 {continue}
            guard let clock = (play["clock"] as? Obj)?["displayValue"] as? String,
                  let abbr = (play["team"] as? Obj)?["abbreviation"] as? String else {throw PlayError.bad("Play incomplete")}
            let team = ["LAR":"LA","WSH":"WAS","JAC":"JAX"][abbr] ?? abbr
            let parts = clock.split(separator:":")
            guard [game.home,game.away].contains(team),parts.count==2,let min = Int(parts[0]),let sec = Int(parts[1]),(0...59).contains(sec),(0...900).contains(min*60+sec) else {throw PlayError.bad("Invalid scoring clock or team")}
            let elapsed = q*900-min*60-sec
            guard elapsed <= 3600-l.remaining || l.state=="post" else {throw PlayError.bad("Waiting for scoreboard")}
            let prefix = desc.range(of:#"\s+(?:-?\d+\s+(?:yd|yard)|pass from|run |rush |field goal)"#,options:[.regularExpression,.caseInsensitive])
            let name = prefix.map{String(desc[..<$0.lowerBound])} ?? ""
            let scorer = kind=="Safety" ? "Defense" : (name.isEmpty || name.count>45 ? "Scorer pending" : name)
            result.append(ScorePlay(team:team,kind:kind,player:scorer,elapsed:elapsed))
        }
        if l.quarter<=4 {
            for (team,points) in [(game.away,l.away),(game.home,l.home)] {
                let events = result.filter{$0.team==team}
                let base = events.reduce(0){$0+($1.kind=="TD" ? 6 : $1.kind=="FG" ? 3 : 2)}
                guard points>=base,points<=base+2*events.filter({$0.kind=="TD"}).count else{throw PlayError.bad("Play log catching up")}
            }
        }
        return result.sorted{$0.elapsed<$1.elapsed}
    }
}
extension ScorePlay {
    func matches(_ p:Candidate)->Bool {
        guard team==p.team,kind==p.kind else{return false}
        func key(_ name:String)->String {
            let words = name.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US")).lowercased().split(whereSeparator:{$0=="." || $0==" "})
            guard let first = words.first,words.count>1 else{return name.lowercased()}
            let tail = words.dropFirst().filter{!["jr","sr","ii","iii","iv","v"].contains($0)}
            return String(first.prefix(1))+tail.joined().filter{$0.isLetter}
        }
        return key(player)==key(p.name)
    }
}
struct ActualLog:View {
    let events:[ScorePlay]
    var body:some View {
        VStack(alignment:.leading,spacing:6){
            ForEach(events.indices,id:\.self){i in
                HStack {
                    Text(events[i].clock).monospacedDigit().frame(width:92,alignment:.leading)
                    Text(events[i].team).bold().frame(width:38,alignment:.leading)
                    Text(events[i].player)
                    Spacer()
                    Text(events[i].kind).bold()
                }.foregroundStyle(actualColor)
            }
        }
    }
}
