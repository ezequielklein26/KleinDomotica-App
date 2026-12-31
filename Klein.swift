import SwiftUI

@main
struct KleinApp: App {
    @StateObject private var home = Home()
    @Environment(\.scenePhase) var phase
    var body: some Scene {
        WindowGroup {
            TabView(selection:$home.page) {
                Tab("Casa",systemImage:"house.fill",value:0) { Dashboard() }
                Tab("Automatizaciones",systemImage:"clock.fill",value:1) { Routines() }
            }
            .sheet(item:$home.panel) { panel in
                switch panel {
                case .settings: SettingsScreen()
                case .order: OrderEditor()
                case .rooms: Rooms()
                case .devices: Devices()
                case .scene: Composer(automatic:false)
                case .automation: Composer(automatic:true)
                }
            }
            .environmentObject(home)
            .preferredColorScheme(.dark)
            .tint(.mint)
            .task { home.resume() }
            .onChange(of:phase) { _,value in
                if value == .active { home.resume() }
                if value == .background { home.stop() }
            }
            .alert("Klein Domótica",isPresented:Binding(get:{ home.error != nil && home.panel == nil },set:{ if !$0 { home.error = nil } })) {
                Button("Aceptar") { home.error = nil }
            } message: { Text(home.error ?? "") }
        }
    }
}

struct Wallpaper: View {
    var body: some View {
        LinearGradient(colors:[Color(red:0.025,green:0.095,blue:0.19),Color(red:0.025,green:0.04,blue:0.09)],startPoint:.top,endPoint:.bottom)
            .overlay {
                RadialGradient(colors:[.teal.opacity(0.64),.clear],center:.topTrailing,startRadius:4,endRadius:470)
            }
            .overlay {
                RadialGradient(colors:[.indigo.opacity(0.5),.clear],center:.leading,startRadius:2,endRadius:330)
            }.ignoresSafeArea()
    }
}

struct Dashboard: View {
    @EnvironmentObject var home: Home
    @State private var room = ""
    @State private var query = ""
    @State private var searching = false
    @State private var selected: Entity?
    @State private var editing: Entity?
    private func toggleFavorite(_ id: String) {
        if !home.layout.favorites.insert(id).inserted { home.layout.favorites.remove(id) }
        home.persist()
    }
    private func rows(_ items: [Entity]) -> [[Entity]] {
        var result = [[Entity]]()
        for item in items {
            if item.style.size != 2, let last = result.last, last.count == 1, last[0].style.size != 2 {
                result[result.count-1].append(item)
            } else { result.append([item]) }
        }
        return result
    }
    private func area(_ e: Entity) -> String { home.area(e) }
    var body: some View {
        let all = home.items.filter { !$0.style.hidden && $0.domain != "automation" }
        let areas = home.roomNames + (all.contains { area($0) == "Sin ambiente" } ? ["Sin ambiente"] : [])
        let filter = areas.contains(room) ? room : ""
        let matches = all.filter { (filter.isEmpty || area($0) == filter) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)) }
        let scenes = matches.filter { $0.domain == "scene" }
        let devices = matches.filter { $0.domain != "scene" }
        let pins = home.layout.favorites
        let groups = Dictionary(grouping:devices,by:area)
        ScrollView {
            LazyVStack(alignment:.leading,spacing:20) {
                HStack {
                    VStack(alignment:.leading,spacing:6) {
                        Text("KLEIN   DOMÓTICA").font(.caption.bold()).tracking(2.5).foregroundStyle(.mint)
                        Text(home.house).font(.largeTitle.bold())
                    }
                    Spacer()
                    if !all.isEmpty {
                        Button {
                            searching.toggle()
                            query = ""
                        } label: { Image(systemName:searching ? "xmark" : "magnifyingglass").frame(width:32,height:36) }
                        .buttonStyle(.glass).accessibilityLabel("Buscar")
                    }
                    MoreMenu()
                }
                if home.demo || !home.notice.isEmpty {
                    Text(home.demo ? "Demostración  ·  " + (home.notice.isEmpty ? "Casa simulada" : home.notice) : home.notice)
                        .font(.subheadline.bold()).foregroundStyle(.orange)
                }
                if all.isEmpty && areas.isEmpty {
                    welcome
                } else {
                    if searching {
                        TextField("Buscar por nombre o entidad",text:$query).padding().glassEffect()
                    }
                    let count = all.filter { $0.domain == "light" && $0.state == "on" }.count
                    HStack {
                        Image(systemName:"lightbulb.fill").foregroundStyle(.yellow)
                        Text(count == 1 ? "1 luz encendida" : "\(count) luces encendidas")
                        Spacer()
                        Text("\(all.count) entidades").foregroundStyle(.secondary)
                    }.font(.subheadline)
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack {
                            ForEach([""] + areas,id:\.self) { name in
                                Button(name.isEmpty ? "Todo" : name) { room = name }
                                    .buttonStyle(.glass).tint(filter == name ? Color.mint : Color.clear)
                                    .foregroundStyle(filter == name ? Color.black : Color.white)
                            }
                        }.padding(.vertical,4)
                    }
                    if !scenes.isEmpty {
                        Text("Escenas").font(.title2.bold())
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack {
                                ForEach(scenes) { scene in
                                    Button { selected = scene } label: {
                                        Label(scene.name,systemImage:scene.icon).padding(7)
                                    }.buttonStyle(.glass)
                                }
                            }.padding(.vertical,3)
                        }
                    }
                    if filter.isEmpty { section("Favoritos",devices.filter { pins.contains($0.id) },pins) }
                    ForEach(areas,id:\.self) { name in
                        section(name,groups[name] ?? [],pins)
                        if (filter.isEmpty || filter == name) && query.isEmpty && groups[name] == nil && name != "Sin ambiente" {
                            Button { home.panel = .devices } label: {
                                Label(name + " · Agregar dispositivo",systemImage:"plus.circle")
                            }.buttonStyle(.glass)
                        }
                    }
                    if matches.isEmpty { Text("Sin resultados").foregroundStyle(.secondary) }
                }
            }.padding(20)
        }
        .background { Wallpaper() }
        .onChange(of:home.demo) { _,_ in room = ""; query = ""; selected = nil }
        .onChange(of:home.address) { _,_ in room = ""; query = ""; selected = nil }
        .sheet(item:$editing) { item in NavigationStack { TileEditor(item:item) } }
        .sheet(item:$selected) { item in
            Details(id:item.id)
                .presentationDetents([.medium,.large])
                .presentationDragIndicator(.visible)
        }
    }
    @ViewBuilder private var welcome: some View {
        VStack(spacing:20) {
            Image(systemName:"house.and.flag.fill").font(.system(size:54)).foregroundStyle(.mint).padding(28).glassEffect(in:.circle)
            if home.connecting { ProgressView("Conectando con tu casa…") }
            else {
                Text(home.online ? "Sin entidades visibles" : "Tu casa, en Klein").font(.title.bold())
                Text(home.online ? "Revisá los permisos de tu usuario." : "Conectá Home Assistant en Ajustes para ver tus ambientes y dispositivos.").foregroundStyle(.secondary)
                Button("Abrir Ajustes") { home.panel = .settings }.buttonStyle(.glassProminent).controlSize(.large)
                if home.address.isEmpty {
                    Button("Explorar casa de prueba") { home.preview() }.buttonStyle(.glass)
                }
            }
        }.multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,70)
    }
    @ViewBuilder private func section(_ title: String,_ list: [Entity],_ pins: Set<String>) -> some View {
        if !list.isEmpty {
            Text(title).font(.title2.bold())
            let lines = rows(list)
            LazyVStack(spacing:12) {
                ForEach(lines.indices,id:\.self) { index in
                    let tiles = lines[index]
                    let wide = tiles[0].style.size == 2
                    HStack(spacing:12) {
                        ForEach(tiles) { item in
                    let pinned = pins.contains(item.id)
                    VStack(alignment:.leading,spacing:item.style.size == 0 ? 1 : 8) {
                        HStack {
                            Button { selected = item } label: {
                                Image(systemName:item.icon).font(.title2).frame(width:40,height:42)
                                    .foregroundStyle(item.active ? Color.teal : Color.mint)
                            }.accessibilityLabel("Detalles de " + item.name)
                            Spacer()
                            if pinned { Image(systemName:"star.fill").font(.caption2) }
                            if item.toggleable {
                                Button {
                                    home.call(item,item.active ? "turn_off" : "turn_on")
                                } label: {
                                    Image(systemName:"power").font(.body.bold()).frame(width:42,height:42)
                                        .background(.primary.opacity(0.10),in:Circle())
                                }.disabled(!item.available || !(home.online || home.demo) || home.busy.contains(item.id))
                                    .accessibilityLabel((item.active ? "Apagar " : "Encender ") + item.name)
                            }
                        }
                        Button { selected = item } label: {
                            VStack(alignment:.leading,spacing:3) {
                                Text(item.name).font(wide ? .title2.bold() : .headline).lineLimit(1)
                                if item.style.size != 0 { Text(item.subtitle).font(.subheadline).opacity(0.7).lineLimit(1) }
                            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                        }
                    }.buttonStyle(.plain).padding(item.style.size == 0 ? 8 : 14)
                        .foregroundStyle(item.active ? Color.black : Color.white)
                        .background(item.active ? Color.white.opacity(0.94) : Color.white.opacity(0.11),in:RoundedRectangle(cornerRadius:26))
                        .overlay { RoundedRectangle(cornerRadius:26).stroke(.white.opacity(0.18)) }
                        .contextMenu {
                            Button("Editar dispositivo",systemImage:"pencil") { editing = item }
                            Button(pinned ? "Quitar de favoritos" : "Agregar a favoritos",systemImage:"star") { toggleFavorite(item.id) }
                        }
                        }
                        if !wide && tiles.count == 1 { Color.clear.frame(height:1).frame(maxWidth:.infinity) }
                    }
                }
            }
        }
    }
}

struct Details: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    let id: String
    @State private var level = 0.0
    @State private var temperature = 22.0
    var body: some View {
        ScrollView {
            if let raw = home.entities[id] {
                let item = home.decorated(raw)
                VStack(spacing:18) {
                    Image(systemName:item.icon).font(.largeTitle).foregroundStyle(.mint)
                    Text(item.name).font(.title.bold())
                    Text(item.subtitle).font(.title3)
                    controls(item)
                        .buttonStyle(.glass).controlSize(.large)
                        .disabled(!(home.online || home.demo) || !item.available || home.busy.contains(id))
                    Text(id).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    Button("Listo") { dismiss() }.buttonStyle(.glass)
                }.frame(maxWidth:.infinity).padding(30)
                .onAppear {
                    level = ((item.attrs["brightness"] as? NSNumber)?.doubleValue ?? 255) / 2.55
                    temperature = (item.attrs["temperature"] as? NSNumber)?.doubleValue ?? 22
                }
            } else { Text("Entidad eliminada").padding() }
        }.background { Wallpaper() }
    }
    @ViewBuilder private func controls(_ e: Entity) -> some View {
        if e.toggleable {
            Button(e.active ? "Apagar" : "Encender") { home.call(e,e.active ? "turn_off" : "turn_on") }
        }
        if e.domain == "light" && (e.attrs["brightness"] is NSNumber || (e.attrs["supported_color_modes"] as? [String] ?? []).contains(where:{ !["onoff","unknown"].contains($0) })) {
            Text("Brillo · \(Int(level.rounded())) %")
            Slider(value:$level,in:1...100,step:1,onEditingChanged:{ editing in
                if !editing { home.call(e,"turn_on",["brightness_pct":level.rounded()]) }
            })
        }
        if e.domain == "cover" {
            let features = e.attrs["supported_features"] as? Int ?? 0
            HStack {
                if features & 1 != 0 { Button("Abrir") { home.call(e,"open_cover") } }
                if features & 8 != 0 { Button("Parar") { home.call(e,"stop_cover") } }
                if features & 2 != 0 { Button("Cerrar") { home.call(e,"close_cover") } }
            }
        }
        if e.domain == "climate" {
            if let modes = e.attrs["hvac_modes"] as? [String] {
                Menu("Modo de climatización") {
                    ForEach(modes,id:\.self) { mode in
                        Button(["cool":"Frío","heat":"Calor","off":"Apagar","fan_only":"Ventilador","dry":"Seco"][mode] ?? mode) {
                            home.call(e,"set_hvac_mode",["hvac_mode":mode])
                        }
                    }
                }
            }
            if e.attrs["temperature"] is NSNumber {
                let low = (e.attrs["min_temp"] as? NSNumber)?.doubleValue ?? 16
                let high = (e.attrs["max_temp"] as? NSNumber)?.doubleValue ?? 30
                let step = (e.attrs["target_temp_step"] as? NSNumber)?.doubleValue ?? 1
                if high > low && step > 0 {
                    Stepper("Objetivo · \(temperature.formatted())°",value:$temperature,in:low...high,step:step)
                    Button("Aplicar temperatura") { home.call(e,"set_temperature",["temperature":temperature]) }
                }
            }
        }
        if ["scene","script"].contains(e.domain) {
            Button("Ejecutar") { home.call(e,"turn_on"); dismiss() }
        } else if !e.toggleable && !["cover","climate"].contains(e.domain) {
            Text("Solo lectura").foregroundStyle(.secondary)
        }
    }
}

struct SettingsScreen: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    @State private var url = ""
    @State private var token = ""
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(home.demo ? "Demostración" : home.online ? "Conectado" : home.connecting ? "Conectando…" : "Sin conexión",systemImage:"network")
                    TextField("http://homeassistant.local:8123",text:$url).keyboardType(.URL)
                    SecureField("Token de larga duración",text:$token)
                    Button("Probar y guardar") {
                        home.connect(Credentials(address:url.trimmingCharacters(in:.whitespacesAndNewlines),token:token.trimmingCharacters(in:.whitespacesAndNewlines)),replace:true)
                        token = ""
                    }.disabled(home.connecting || token.isEmpty || url.isEmpty)
                } header: { Text("Home Assistant") } footer: {
                    Text("Generá el token en tu perfil de Home Assistant → Seguridad. Se guarda en el llavero de este dispositivo. Usá HTTPS para acceso remoto. HTTP transmite el token sin cifrar y solo se admite en red local de confianza.")
                }
                if !home.address.isEmpty {
                    Section("Conexión guardada") {
                        Text(home.address)
                        Button("Reconectar") { home.clear(); home.resume(); home.page = 0; dismiss() }
                        Button("Olvidar esta casa",role:.destructive) { confirm = true }
                    }
                } else if !home.connecting {
                    Button(home.demo ? "Salir de la demostración" : "Explorar casa de prueba") {
                        if home.demo { home.clear() } else { home.preview() }
                    }
                }
                if home.online || home.demo { BackupControls() }
                Section("Klein Domótica · 1.0") {
                    Text("Mantené apretada una tarjeta para agregarla a favoritos. El botón de encendido actúa sobre el equipo. Tocá el nombre para ver los controles.")
                }
            }
            .scrollContentBackground(.hidden).background { Wallpaper() }
            .navigationTitle("Configuración")
            .toolbar { Button("Listo") { dismiss() } }
            .alert("Conexión",isPresented:Binding(get:{ home.error != nil },set:{ if !$0 { home.error = nil } })) {
                Button("Aceptar") { home.error = nil }
            } message: { Text(home.error ?? "") }
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .onAppear { if url.isEmpty { url = home.address } }
            .confirmationDialog("¿Borrar la conexión de este iPhone?",isPresented:$confirm) {
                Button("Olvidar casa",role:.destructive) { home.forget(); url = ""; token = "" }
            }
        }
    }
}
