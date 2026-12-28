import Foundation

struct Game: Identifiable, Codable {
    let id:String, year:Int, week:Int, day:String, time:String, away:String, home:String
    let a:Int?, h:Int?, neutral:Bool, spread:Double?, total:Double?, am:Double?, hm:Double?
    var referee:String?, roof:String?
    var awayQB:String? = nil, homeQB:String? = nil, awayQBName:String? = nil, homeQBName:String? = nil
    var final:Bool { a != nil && h != nil }
    var margin:Double { Double((h ?? 0)-(a ?? 0)) }
    var points:Double { Double((h ?? 0)+(a ?? 0)) }
    var start:Date? { Game.clock.date(from: day+" "+time) }
    static let clock:DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier:"en_US_POSIX")
        f.timeZone = TimeZone(identifier:"America/New_York")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()
    static func parse(_ csv:String) -> [Game] {
        var lines = csv.split(whereSeparator: {$0.isNewline}).makeIterator()
        guard let head = lines.next() else {return []}
        let fields = head.split(separator:",")
        let names = "game_id season week gameday gametime away_team away_score home_team home_score location away_moneyline home_moneyline spread_line total_line".split(separator:" ")
        let qbIndex = ["away_qb_id","home_qb_id","away_qb_name","home_qb_name"].map{key in fields.firstIndex{$0==key}}
        let refIndex = fields.firstIndex(of:"referee"), roofIndex = fields.firstIndex(of:"roof")
        let indices = names.compactMap{fields.firstIndex(of:$0)}
        guard indices.count == names.count, let last = indices.max() else {return []}
        var games = [Game](), ids = Set<String>()
        while let line = lines.next() {
            let parts = line.split(separator:",",omittingEmptySubsequences:false)
            guard parts.count > last else {continue}
            let p = indices.map{String(parts[$0])}
            guard let y = Int(p[1]),let w = Int(p[2]),p[3].count == 10,!p[0].isEmpty,ids.insert(p[0]).inserted else {continue}
            func num(_ i:Int)->Double? {guard let n = Double(p[i]),n.isFinite else{return nil};return n}
            func optional(_ i:Int?)->String? {
                guard let i, parts.indices.contains(i) else{return nil}
                let v = String(parts[i]).trimmingCharacters(in:CharacterSet(charactersIn:" \""))
                return v.isEmpty || v=="NA" ? nil : v
            }
            games.append(Game(id:p[0],year:y,week:w,day:p[3],time:p[4],away:p[5],home:p[7],a:Int(p[6]),h:Int(p[8]),neutral:p[9]=="Neutral",spread:num(12),total:num(13),am:num(10),hm:num(11),referee:optional(refIndex) ?? published[p[0]],roof:optional(roofIndex),awayQB:optional(qbIndex[0]),homeQB:optional(qbIndex[1]),awayQBName:optional(qbIndex[2]),homeQBName:optional(qbIndex[3])))
        }
        return games.sorted{($0.day,$0.time,$0.id)<($1.day,$1.time,$1.id)}
    }
}

extension Game {
    // Keep a refreshed local file unless the app shipped with later results.
    static func newest(_ local:[Game],_ bundled:[Game])->[Game] {
        func finals(_ list:[Game])->Int {list.filter{$0.final}.count}
        return local.isEmpty || finals(bundled)>finals(local) ? bundled : local
    }
}
func cdf(_ z:Double)->Double { 0.5 * erfc(-z/sqrt(2)) }
func pct(_ n:Double)->String {String(format:"%.1f%%",100*n)}
func one(_ n:Double)->String {String(format:"%.1f",n)}
struct Forecast:Identifiable,Codable {
    let game:Game, sum:Double
    var diff:Double, record:Record?, original:Double? = nil, enabled:Bool? = nil
    var trial:PressureDelta? = nil
    var qb:QBDelta? = nil
    var id:String {game.id}
    var win:Double {cdf(diff/13.5)}
    var cover:Double? {game.spread.map{cdf((diff-$0)/13.5)}}
    var over:Double? {game.total.map{cdf((sum-$0)/13.5)}}
    var home:Double {(sum+diff)/2}
    var away:Double {(sum-diff)/2}
    var market:Double? {
        func imp(_ v:Double)->Double { v<0 ? -v/(100-v) : 100/(100+v) }
        guard let a = game.am,let h = game.hm,a != 0,h != 0 else{return nil}
        return imp(h)/(imp(h)+imp(a))
    }
    func probability(_ m:Int)->Double? { [win,cover,over,market][m] }
    func outcome(_ m:Int,_ g:Game)->Double? {
        guard g.final else {return nil}
        if m==1 {return game.spread.map{g.margin-$0}}
        if m==2 {return game.total.map{g.points-$0}}
        return g.margin
    }
    func pick(_ m:Int)->String {
        guard let p = probability(m),p != 0.5 else{return "Pass"}
        if m==2 {return (p>0.5 ? "Over " : "Under ")+one(game.total!)}
        let team = p>0.5 ? game.home : game.away
        return m==1 ? team+String(format:" %+.1f",p>0.5 ? -game.spread! : game.spread!) : team
    }
}
struct Strength {
    var attack = 0.0, defense = 0.0
    mutating func decay(){attack *= 0.62; defense *= 0.62}
}
func replay(_ games:[Game],ending:((SeasonState)->Void)? = nil)->[Forecast] {
    var ratings = [String:Strength](), year = 0, base = 21.5, result = [Forecast]()
    var day = "", frozenBase = base, frozen = ratings
    var history = [String:Record](), prior = history
    for game in games {
        if year != game.year {
            for k in ratings.keys { ratings[k]?.decay() }
            year = game.year
        }
        if day != game.day {
            day = game.day
            prior = history
            frozenBase = base
            frozen = ratings
        }
        let h = teamKey(game.home), a = teamKey(game.away)
        var x = frozen[h,default:Strength()], y = frozen[a,default:Strength()]
        let edge = game.neutral ? 0.0 : 0.95
        let home = frozenBase+x.attack-y.defense+edge, away = frozenBase+y.attack-x.defense-edge
        let stats = game.referee.map{prior[$0] ?? Record()}
        result.append(Forecast(game:game,sum:home+away,diff:home-away,record:stats))
        if let name = game.referee,game.final,!game.neutral {
            history[name,default:Record()].add(game.margin,home-away)
        }
        if let hs = game.h, let ascore = game.a {
            let e = min(22,max(-22,Double(hs)-home)), f = min(22,max(-22,Double(ascore)-away))
            x.attack += 0.084*e; y.defense -= 0.061*e
            y.attack += 0.084*f; x.defense -= 0.061*f
            ratings[h] = x; ratings[a] = y
            base += 0.006*(game.points/2-base)
        }
    }
    ending?(SeasonState(teams:ratings,base:base))
    return result
}
struct Stats {
    var won = 0, lost = 0, pushes = 0, error = 0.0
    var n:Int {won+lost}
    var rate:String {n>0 ? pct(Double(won)/Double(n)) : "—"}
    init(_ list:[Forecast],_ m:Int,_ floor:Double = 0) {
        for f in list {
            guard let p = f.probability(m),p != 0.5,max(p,1-p)>=floor,let v = f.outcome(m,f.game) else {continue}
            if v==0 {pushes+=1;continue}
            if (p>0.5)==(v>0){won+=1}else{lost+=1}
            error += pow(p-(v>0 ? 1 : 0),2)
        }
    }
}
struct Simulation {
    var bins = Array(repeating:0,count:25)
    var high = 0, both = 0, close = 0
    init(_ f:Forecast) {
        var seed:UInt64 = 307
        func uniform()->Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return (Double(seed>>11)+0.5)/9007199254740992
        }
        for _ in 0..<100000 {
            let r = sqrt(-2*log(uniform()))*13.5/sqrt(2), t = 2*Double.pi*uniform()
            let h = max(0,Int((f.home+r*cos(t)).rounded()))
            let a = max(0,Int((f.away+r*sin(t)).rounded()))
            bins[min(24,(h+a)/4)]+=1
            if h+a>=50 {high+=1}
            if min(h,a)>=20 {both+=1}
            if abs(h-a)<=7 {close+=1}
        }
    }
}
struct Entry:Codable,Identifiable {
    let f:Forecast, stamp:Date
    var scoring:ScoreModel? = nil
    var horizon:Horizon? = nil
    var id:String {f.id}
}
