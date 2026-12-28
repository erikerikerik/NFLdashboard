import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ReportSection<Content:View>:View {
    let title:String
    @Binding var expanded:Bool
    let printing:Bool
    @ViewBuilder var content:()->Content
    var body:some View {
        if printing {
            Text(title).bold()
            if expanded {content()}
        } else {DisclosureGroup(title,isExpanded:$expanded,content:content)}
    }
}

@MainActor enum DashboardJPEG {
    static func encode<V:View>(_ view:V)throws -> Data {
        let renderer = ImageRenderer(content:view.environment(\.colorScheme,.dark))
        renderer.scale = 2
        renderer.isOpaque = true
        guard let image = renderer.cgImage,
              let bytes = NSBitmapImageRep(cgImage:image).representation(using:.jpeg,properties:[.compressionFactor:0.94]) else {
            throw PlayError.bad("Could not render the full dashboard.")
        }
        return bytes
    }
    static var picker:NSSharingServicePicker?
    static func present(_ data:Data,filename:String,share:Bool,window:NSWindow,store:Store)throws {
        if share {
            guard let view = window.contentView else {throw PlayError.bad("Dashboard unavailable.")}
            let fm = FileManager.default
            let base = fm.temporaryDirectory.appendingPathComponent("Fieldline-JPEG",isDirectory:true)
            let dir = base.appendingPathComponent(UUID().uuidString,isDirectory:true)
            try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            for old in (try? fm.contentsOfDirectory(at:base,includingPropertiesForKeys:[.creationDateKey])) ?? [] {
                if UUID(uuidString:old.lastPathComponent) != nil,let created = try? old.resourceValues(forKeys:[.creationDateKey]).creationDate,created.timeIntervalSinceNow < -86400 {try? fm.removeItem(at:old)}
            }
            let file = dir.appendingPathComponent(filename)
            try data.write(to:file,options:.atomic)
            let menu = NSSharingServicePicker(items:[file])
            picker = menu
            let anchor = NSRect(x:view.bounds.maxX-80,y:view.isFlipped ? 105 : view.bounds.maxY-105,width:1,height:1)
            menu.show(relativeTo:anchor,of:view,preferredEdge:.minY)
        } else {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.jpeg]
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = filename
            panel.title = "Save full matchup dashboard"
            panel.beginSheetModal(for:window){result in
                guard result == .OK,let url = panel.url else{return}
                do {try data.write(to:url,options:.atomic)}
                catch {store.error=error.localizedDescription}
            }
        }
    }
}

extension Match {
    @MainActor func exportJPEG(share:Bool) {
        guard let window = NSApp.mainWindow ?? NSApp.keyWindow else {s.error="No dashboard window available.";return}
        let now = Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let name = "Fieldline-\(g.away)-at-\(g.home)-\(formatter.string(from:now)).jpg"
        do {
            let data = try DashboardJPEG.encode(report(now).environmentObject(s))
            try DashboardJPEG.present(data,filename:name,share:share,window:window,store:s)
        } catch {s.error=error.localizedDescription}
    }
    func report(_ date:Date)->some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("Fieldline",systemImage:"football.fill").font(.system(size:23,weight:.bold,design:.rounded)).foregroundStyle(lime)
                Spacer()
                Text(date.formatted(date:.abbreviated,time:.standard)+" "+(TimeZone.current.abbreviation() ?? "")).foregroundStyle(dim)
            }
            Divider()
            HStack {
                VStack(alignment:.leading,spacing:5){
                    Text(["NFL    /    WEEK",String(g.week),"   /   ",g.day,g.time,g.time.isEmpty ? "" : "ET"].joined(separator:" ")).tagStyle()
                    Text((teams[g.away] ?? g.away)+" at "+(teams[g.home] ?? g.home)).font(.largeTitle.bold())
                }
                Spacer()
                if g.final {Text("Final  \(g.a ?? 0) – \(g.h ?? 0)").bold()}
                else {Text(s.live ? "●  Live on" : "Live off").foregroundStyle(s.live ? lime : dim)}
                Text(showing ? "●  Actual on" : "Actual off").foregroundStyle(showing ? actualColor : dim)
            }
            if s.live && !g.final {
                LivePanel(f:f,last:.constant(board),failure:.constant(feedError),printing:true)
                Text("PREGAME FORECAST").tagStyle()
            }
            HStack(spacing:12) {
                scoreCard(printing:true).frame(width:490)
                marketsView
            }.fixedSize(horizontal:false,vertical:true)
            if s.experimental {TrialCard(f:f)}
            HistoryComparison(f:f)
            ScorePage(f:f,showActual:showing,events:recorded ?? [],status:status,mode:.constant(mode),pick:.constant(pick),full:.constant(full),replayOpen:.constant(replayOpen),printing:true)
            QBView(f:f,printing:true)
            RefView(f:f,printing:true)
            if !g.final {
                Conditions(g:g,weather:.constant(weather),injuries:.constant(injuries),printing:true)
            }
            Distribution(sim:s.simulation(f)).fixedSize(horizontal:false,vertical:true)
            HStack {
                Text("Fieldline \(appVersion)  ·  NFL matchup forecast").bold()
                Spacer()
                Text("Data by nflverse"+(s.live && !g.final ? " and ESPN" : ""))
            }.foregroundStyle(dim).font(.caption)
        }
        .padding(30).frame(width:1040).fixedSize(horizontal:false,vertical:true)
        .foregroundStyle(.white).background(Color(red:0.065,green:0.079,blue:0.098))
    }
}
