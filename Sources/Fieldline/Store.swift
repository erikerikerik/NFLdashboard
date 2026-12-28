import SwiftUI
@MainActor final class Store:ObservableObject {
    @Published var bank = ForecastBank([]) {didSet {models.clear();audit=nil}}
    let models = Cache<ScoreModel?>()
    let simulations = Cache<Simulation>()
    @Published var audit:ScoringAudit?
    @Published var qbs = QuarterbackBook()
    @Published var useQB = UserDefaults.standard.object(forKey:"useQB") as? Bool ?? true {
        didSet {UserDefaults.standard.set(useQB,forKey:"useQB")}
    }
    @Published var qbOverrides = UserDefaults.standard.dictionary(forKey:"quarterbacks") as? [String:String] ?? [:]
    @Published var horizon = Horizon(rawValue:UserDefaults.standard.string(forKey:"teamHistory") ?? "") ?? .all {
        didSet {UserDefaults.standard.set(horizon.rawValue,forKey:"teamHistory")}
    }
    var all:[Forecast] {bank.rows[horizon] ?? []}
    @Published var useRef = UserDefaults.standard.bool(forKey:"useRef") {
        didSet {UserDefaults.standard.set(useRef,forKey:"useRef")}
    }
    @Published var overrides = UserDefaults.standard.dictionary(forKey:"assignments") as? [String:String] ?? [:]
    var names:[String] {Array(Set(all.filter{$0.game.year >= year-2 && $0.game.year<=year}.compactMap{$0.game.referee})).sorted()}
    func preview(_ f:Forecast,mode:Horizon? = nil)->Forecast {
        let window=mode ?? horizon
        guard let name = overrides[f.id],!f.game.final else{return applyTrial(tuned(f))}
        var g = f.game
        g.referee = name
        var r = Record()
        for past in bank.rows[window == .adaptive ? .all : window] ?? [] where past.game.year>=window.start(g.year) && past.game.day<g.day && past.game.final && !past.game.neutral && past.game.referee==name {
            r.add(past.game.margin,past.diff)
        }
        return applyTrial(tuned(Forecast(game:g,sum:f.sum,diff:f.diff,record:r)))
    }
    @Published var experimental = false
    @Published var trials=[String:PressureDelta]()
    @Published var actual = false
    @Published var live = false
    @Published var plays = PlayArchive() {didSet {models.clear();audit=nil}}
    @Published var progress = ""
    var playFile:URL {dir.appendingPathComponent("plays-v1.json")}
    func updatePlays() async {
        guard progress.isEmpty else{return}
        defer {progress=""}
        let season = year
        for y in [season,season-1,season-2] where y>=1999 {
            if y != season && plays.keys.contains(where:{$0.hasPrefix("\(y)_")}) {continue}
            progress = "Loading \(y)…"
            do {
                let data = try await PlayData.download(y)
                let prior = plays.filter{$0.key.hasPrefix("\(y)_")}
                guard data.count>=prior.count else{throw PlayError.bad("Partial play file. Kept previous scores.")}
                let merged = plays.merging(data){_,new in new}
                try write(JSONEncoder().encode(merged),playFile)
                plays = merged;rebuildTrials()
            } catch {self.error = error.localizedDescription;return}
        }
    }
    @Published var absences = UserDefaults.standard.dictionary(forKey:"absences12") as? [String:[String]] ?? [:]
    func excluded(_ f:Forecast)->Set<String> {
        if f.game.final {return []}
        return absences[f.id].map{Set($0)} ?? []
    }
    func model(_ f:Forecast)->ScoreModel? {
        let omit = excluded(f)
        let key = [f.id,String(f.home),String(f.away),omit.sorted().joined(separator:",")].joined(separator:"|")
        return models.get(key){ScoreModel(f,all,plays,omit:omit)}
    }
    func simulation(_ f:Forecast)->Simulation {
        simulations.get("\(f.home)|\(f.away)"){Simulation(f)}
    }
    func runAudit() async {
        let rows = bank.rows[.all] ?? [], archive = plays
        guard audit==nil,let latest = rows.last(where:{$0.game.final && archive[$0.id] != nil})?.game.year else{return}
        let task = Task.detached(priority:.utility){ScoringAudit.run(rows,archive,year:latest)}
        let result = await withTaskCancellationHandler {await task.value} onCancel:{task.cancel()}
        if !Task.isCancelled {audit = result}
    }
    func setExcluded(_ names:Set<String>,_ f:Forecast) {
        absences[f.id] = names.sorted()
        UserDefaults.standard.set(absences,forKey:"absences12")
    }
    @Published var book = [Entry]()
    @Published var year = 2026; @Published var week = 16; @Published var selected = ""; @Published var page = 0
    @Published var busy = false; @Published var error = ""
    let dir = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Fieldline")
    var dataURL:URL {dir.appendingPathComponent("games.csv")}
    var ledger:URL {dir.appendingPathComponent("picks.json")}
    var years:[Int] {Array(Set(all.map{$0.game.year})).sorted(by:>)}
    var weeks:[Int] {Array(Set(all.filter{$0.game.year==year}.map{$0.game.week})).sorted()}
    var slate:[Forecast] {all.filter{$0.game.year==year && $0.game.week==week}}
    var focus:Forecast? {(slate.first{$0.id==selected} ?? slate.first).map{preview($0)}}
    var locked = false
    init(){
        let url = Bundle.main.url(forResource:"games",withExtension:"csv") ?? URL(fileURLWithPath:"games.csv")
        func load(_ file:URL)->[Game] {Game.parse((try? String(contentsOf:file,encoding:.utf8)) ?? "")}
        let games = Game.newest(load(dataURL),load(url))
        bank = ForecastBank(games)
        if FileManager.default.fileExists(atPath:ledger.path) {
            do {book = try JSONDecoder().decode([Entry].self,from:Data(contentsOf:ledger))}
            catch {locked = true; self.error = "Can't read saved picks. Saving is disabled to protect the original file."}
        }
        for file in [Bundle.main.url(forResource:"plays",withExtension:"json"),playFile].compactMap({$0}) {
            if let data = try? Data(contentsOf:file),let more = try? JSONDecoder().decode(PlayArchive.self,from:data) {plays.merge(more){_,new in new}}
        }
        rebuildTrials();rebuildQuarterbacks()
        jump()
    }
    func jump() {
        let future = all.filter{!$0.game.final && ($0.game.start ?? .distantPast)>Date()}
        if let f = future.first ?? all.last {
            year = f.game.year; week = f.game.week
            selected = future.first(where:{$0.game.week==week && ($0.game.home=="SF" || $0.game.away=="SF")})?.id ?? f.id
            page = 0
        }
    }
    func write(_ data:Data,_ url:URL)throws {
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        try data.write(to:url,options:.atomic)
    }
    func save(_ f:Forecast) {
        guard !locked,!book.contains(where:{$0.id==f.id}),!f.game.final,let start = f.game.start,start>Date() else {error = "Only upcoming games can be saved once.";return}
        let next = [Entry(f:f,stamp:Date(),scoring:model(f),horizon:horizon)]+book
        do {try write(JSONEncoder().encode(next),ledger);book = next}
        catch {self.error = error.localizedDescription}
    }
    func refresh() async {
        busy = true
        defer {busy = false}
        do {
            let url = URL(string:"https://raw.githubusercontent.com/nflverse/nfldata/master/data/games.csv")!
            let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:20))
            let updated = await Task.detached { ForecastBank(Game.parse(String(decoding:data,as:UTF8.self))) }.value
            let next = updated.rows[.all] ?? []
            guard (response as? HTTPURLResponse)?.statusCode==200,next.count>=all.count,
                  next.filter({$0.game.final}).count>=all.filter({$0.game.final}).count,!next.isEmpty else {error = "Incomplete schedule. Kept the existing data.";return}
            try write(data,dataURL);bank = updated;rebuildTrials();rebuildQuarterbacks();jump()
        } catch {self.error = "Kept the local schedule. "+error.localizedDescription}
    }
}
