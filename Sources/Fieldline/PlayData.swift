import Foundation
import zlib

struct ScorePlay:Codable {
    let team:String, kind:String, player:String, elapsed:Int
    var slot:Int {min(11,max(0,(elapsed-1)/300))}
    var clock:String {
        let q = min(3,max(0,(elapsed-1)/900)), left = 900-(elapsed-q*900)
        return String(format:"Q%d  %d:%02d",q+1,left/60,left%60)
    }
}
struct Usage:Codable {
    var touches = 0, red = 0, td = 0, kicks = 0, made = 0
}
struct Box:Codable {
    var pressure:[String:[Double]]? = nil
    var events = [ScorePlay]()
    var usage = [String:[String:Usage]]()
}
typealias PlayArchive = [String:Box]
enum PlayError:LocalizedError {
    case bad(String)
    var errorDescription:String? {switch self {case .bad(let s):return s}}
}
enum PlayData {
    static func download(_ year:Int) async throws -> PlayArchive {
        let u = URL(string:"https://github.com/nflverse/nflverse-data/releases/download/pbp/play_by_play_\(year).csv.gz")!
        let (url,response) = try await URLSession.shared.download(for:URLRequest(url:u,timeoutInterval:90))
        guard let http = response as? HTTPURLResponse,http.statusCode==200 else {throw PlayError.bad("No play file for \(year) (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)).")}
        return try parse(url)
    }
    static func parse(_ url:URL)throws ->PlayArchive {
        guard let file = gzopen(url.path,"rb") else {throw PlayError.bad("Cannot read the play file.")}
        defer {gzclose(file)}
        var buffer = [UInt8](repeating:0,count:65536)
        var raw = [UInt8](), fields = [String](), quoted = false, column = 0
        var names = [String:Int](), wanted = Set<Int>(), archive = PlayArchive()
        let keys = "game_id posteam qtr quarter_seconds_remaining td_team td_player_name touchdown field_goal_result kicker_player_name play_type rusher_player_name receiver_player_name yardline_100 two_point_attempt safety defteam".split(separator:" ").map(String.init)
        func row()throws {
            if names.isEmpty {
                for (i,key) in fields.enumerated() where keys.contains(key) || ["epa","qb_hit","sack"].contains(key) {names[key]=i;wanted.insert(i)}
                guard keys.allSatisfy({names[$0] != nil}) else {throw PlayError.bad("Missing play fields: "+keys.filter{names[$0]==nil}.joined(separator:", "))}
                return
            }
            func get(_ name:String)->String {
                guard let i = names[name],fields.indices.contains(i),fields[i] != "NA" else{return ""}
                return fields[i]
            }
            let id = get("game_id"), team = get("posteam")
            if !id.isEmpty,!team.isEmpty,get("play_type")=="pass",names["qb_hit"] != nil,names["sack"] != nil,let e=Double(get("epa")),e.isFinite {
                if archive[id]==nil {archive[id]=Box()}
                if archive[id]!.pressure==nil {archive[id]!.pressure=[:]}
                var t=archive[id]!.pressure![team] ?? [0,0,0]
                t[0]+=1
                if get("qb_hit")=="1" || get("sack")=="1" {t[1]+=1;t[2]+=e}
                archive[id]!.pressure![team]=t
            }
            guard !id.isEmpty,let q = Int(get("qtr")),(1...4).contains(q),let left = Int(get("quarter_seconds_remaining")),(0...900).contains(left),get("play_type") != "no_play",get("two_point_attempt") != "1" else{return}
            if archive[id]==nil {archive[id]=Box()}
            let seconds = (q-1)*900+900-left
            let target = get("receiver_player_name"), runner = get("rusher_player_name")
            let name = target.isEmpty ? runner : target
            if !name.isEmpty && !team.isEmpty {
                archive[id]!.usage[team,default:[:]][name,default:Usage()].touches+=1
                if (Int(get("yardline_100")) ?? 100)<=20 {archive[id]!.usage[team,default:[:]][name,default:Usage()].red+=1}
            }
            if get("touchdown")=="1" {
                let side = get("td_team"), scorer = get("td_player_name")
                if !side.isEmpty {
                    archive[id]!.events.append(ScorePlay(team:side,kind:"TD",player:scorer,elapsed:seconds))
                    if !scorer.isEmpty {archive[id]!.usage[side,default:[:]][scorer,default:Usage()].td+=1}
                }
            } else if !get("field_goal_result").isEmpty && !team.isEmpty {
                let k = get("kicker_player_name")
                archive[id]!.usage[team,default:[:]][k,default:Usage()].kicks+=1
                if get("field_goal_result")=="made" {
                    archive[id]!.events.append(ScorePlay(team:team,kind:"FG",player:k,elapsed:seconds))
                    archive[id]!.usage[team,default:[:]][k,default:Usage()].made+=1
                }
            } else if get("safety")=="1" && !get("defteam").isEmpty {
                archive[id]!.events.append(ScorePlay(team:get("defteam"),kind:"Safety",player:"Defense",elapsed:seconds))
            }
        }
        func consume(_ byte:UInt8)throws {
            if byte==34 {quoted.toggle();return}
            if !quoted && (byte==44 || byte==10) {
                fields.append(String(decoding:raw,as:UTF8.self));raw.removeAll(keepingCapacity:true);column+=1
                if byte==10 {
                    try row()
                    fields.removeAll(keepingCapacity:true);column=0
                }
            } else if byte != 13 && (names.isEmpty || wanted.contains(column)) {raw.append(byte)}
        }
        while true {
            let n = gzread(file,&buffer,UInt32(buffer.count))
            if n<0 {throw PlayError.bad("Damaged play file.")}
            if n==0 {break}
            for i in 0..<Int(n){try consume(buffer[i])}
        }
        if column>0 {try consume(10)}
        guard !archive.isEmpty,archive.values.contains(where:{!$0.events.isEmpty}) else {throw PlayError.bad("No scoring events found.")}
        return archive
    }
}
