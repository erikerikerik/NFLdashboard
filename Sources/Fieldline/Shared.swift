import SwiftUI
let lime = Color(red:0.77,green:0.96,blue:0.38), sky = Color(red:0.41,green:0.78,blue:1)
let panel = Color(red:0.113,green:0.137,blue:0.164), dim = Color(white:0.69)
let markets = ["Winner","Spread","Total","Favorite"]
let teams = Dictionary(uniqueKeysWithValues:"ARI Cardinals|ATL Falcons|BAL Ravens|BUF Bills|CAR Panthers|CHI Bears|CIN Bengals|CLE Browns|DAL Cowboys|DEN Broncos|DET Lions|GB Packers|HOU Texans|IND Colts|JAX Jaguars|KC Chiefs|LA Rams|LAC Chargers|LV Raiders|MIA Dolphins|MIN Vikings|NE Patriots|NO Saints|NYG Giants|NYJ Jets|PHI Eagles|PIT Steelers|SEA Seahawks|SF 49ers|TB Buccaneers|TEN Titans|WAS Washington|OAK Raiders|SD Chargers|STL Rams".components(separatedBy:"|").map{let p = $0.components(separatedBy:" ");return(p[0],p[1])})
extension View {
    func tile()->some View {padding(14).background(panel,in:RoundedRectangle(cornerRadius:16))}
    func tagStyle()->some View {font(.system(size:11,weight:.bold)).tracking(1.3).foregroundStyle(dim)}
}
func grade(_ f:Forecast,_ g:Game,_ m:Int)->String {
    guard let p = f.probability(m),p != 0.5,let v = f.outcome(m,g) else{return "—"}
    return v==0 ? "Push" : ((v>0)==(p>0.5) ? "Win":"Loss")
}
