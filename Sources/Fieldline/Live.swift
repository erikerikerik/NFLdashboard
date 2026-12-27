import Foundation

struct LiveGame {
    let away:Int, home:Int, quarter:Int, seconds:Int
    let state:String, detail:String, possession:String?, situation:String
    let checked:Date
    var eventID:String? = nil
    var canProject:Bool {state=="in" && (1...4).contains(quarter) && remaining>0}
    var remaining:Int {max(0,(4-quarter)*900+seconds)}
    var phase:String {
        if state=="post" {return "Final"}
        if state=="pre" {return detail}
        if quarter>4 {return "Overtime"}
        if detail.lowercased().contains("half") {return "Halftime"}
        return String(format:"Q%d   %d:%02d",quarter,seconds/60,seconds%60)
    }
    static func fetch(_ g:Game)async throws ->LiveGame {
        let day = g.day.replacingOccurrences(of:"-",with:"")
        guard let url = URL(string:"https://site.api.espn.com/apis/site/v2/sports/football/nfl/scoreboard?dates="+day) else {throw URLError(.badURL)}
        let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12))
        guard (response as? HTTPURLResponse)?.statusCode==200 else {throw URLError(.badServerResponse)}
        return try parse(data,g)
    }
    static func parse(_ data:Data,_ g:Game)throws ->LiveGame {
        typealias Obj = [String:Any]
        let root = try JSONSerialization.jsonObject(with:data) as? Obj
        for event in root?["events"] as? [Obj] ?? [] {
            guard let c = (event["competitions"] as? [Obj])?.first,let sides = c["competitors"] as? [Obj] else{continue}
            func side(_ key:String,_ code:String)->Obj? {
                sides.first {item in
                    guard let team = item["team"] as? Obj, let abbr = team["abbreviation"] as? String else{return false}
                    return item["homeAway"] as? String==key && (["LAR":"LA","WSH":"WAS","JAC":"JAX"][abbr] ?? abbr)==code
                }
            }
            guard let a = side("away",g.away),let h = side("home",g.home),
                  let status = (event["status"] ?? c["status"]) as? Obj,let type = status["type"] as? Obj,
                  let state = type["state"] as? String,["pre","in","post"].contains(state) else {continue}
            func score(_ x:Obj)->Int? {Int(x["score"] as? String ?? "") ?? (x["score"] as? Int)}
            let q = status["period"] as? Int ?? 0
            let clock = (status["clock"] as? NSNumber)?.intValue ?? -1
            guard state=="pre" || (score(a) != nil && score(h) != nil),
                state != "in" || (q>0 && (0...900).contains(clock)) else{throw PlayError.bad("Incomplete score or clock.")}
            let sit = c["situation"] as? Obj
            let ball = sit?["possession"] as? String
            var owner:String?
            if let ball, !ball.isEmpty {
                if ball == h["id"] as? String {owner=g.home}
                if ball == a["id"] as? String {owner=g.away}
            }
            let text = type["shortDetail"] as? String ?? ""
            if state=="in" && ["delay","suspend","postpone"].contains(where:{text.lowercased().contains($0)}) {throw PlayError.bad(text)}
            return LiveGame(away:score(a) ?? 0,home:score(h) ?? 0,quarter:q,seconds:max(0,clock),state:state,detail:text,possession:owner,situation:sit?["downDistanceText"] as? String ?? "",checked:Date(),eventID:event["id"] as? String)
        }
        throw PlayError.bad("No matching ESPN game on "+g.day+".")
    }
}

// Compound Poisson model of additional regulation points from TD + PAT and FG events.
struct LiveEstimate {
    var homeWin = 0.0, tied = 0.0, awayWin = 0.0
    var cover = 0.0, spreadPush = 0.0, over = 0.0, totalPush = 0.0
    let projectedHome:Double, projectedAway:Double
    let homeNext:Double, awayNext:Double, noMore:Double
    static func distribution(_ points:Double)->[Double] {
        let td = points*0.77/7, fg = points*0.23/3
        var p = [Double](repeating:0,count:121)
        p[0] = exp(-td-fg)
        for i in 3..<p.count {
            let a = 3*fg*p[i-3]
            let b = i>=7 ? 7*td*p[i-7] : 0
            p[i] = (a+b)/Double(i)
        }
        let sum = p.reduce(0,+)
        return p.map{$0/sum}
    }
    init(_ f:Forecast,_ live:LiveGame){
        let t = Double(live.remaining)/3600
        let hp = max(0,f.home)*t, ap = max(0,f.away)*t
        projectedHome = Double(live.home)+hp
        projectedAway = Double(live.away)+ap
        let h = Self.distribution(hp), a = Self.distribution(ap)
        noMore = h[0]*a[0]
        homeNext = (1-noMore)*hp/max(0.000001,hp+ap)
        awayNext = 1-noMore-homeNext
        for i in h.indices where h[i]>1e-12 {
            for j in a.indices where a[j]>1e-12 {
                let prob = h[i]*a[j]
                let margin = Double(live.home+i-live.away-j)
                let total = Double(live.home+i+live.away+j)
                if margin>0 {homeWin+=prob} else if margin==0 {tied+=prob} else {awayWin+=prob}
                if let line = f.game.spread {
                    if margin>line {cover+=prob} else if margin==line {spreadPush+=prob}
                }
                if let line = f.game.total {
                    if total>line {over+=prob} else if total==line {totalPush+=prob}
                }
            }
        }
    }
}
