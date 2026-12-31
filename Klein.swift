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
                case .selection: AccessorySelection()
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
            .task(id:home.online && home.registryReady && home.panel == nil && home.layout.selectionComplete != true) {
                guard home.online, home.registryReady, home.panel == nil, home.layout.selectionComplete != true else { return }
                try? await Task.sleep(for:.milliseconds(450))
                guard !Task.isCancelled, home.online, home.panel == nil else { return }
                home.panel = .selection
            }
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
    @State private var arranging = false
    @State private var dragKey = UUID().uuidString
    @State private var feedback = 0
    @State private var lastHidden: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motion: Animation? { reduceMotion ? nil : .spring(duration:0.32,bounce:0.18) }
    private var pendingSelection: Bool { !home.demo && home.layout.selectionComplete != true && !home.address.isEmpty }
    private func arrange(_ value: Bool) {
        guard arranging != value else { return }
        dragKey = UUID().uuidString
        feedback += 1
        withAnimation(motion) { arranging = value; lastHidden = nil }
    }
    private func resize(_ item: Entity) {
        let next = (item.style.size + 1) % 3
        withAnimation(motion) { home.layout.styles[item.id,default:TileStyle()].size = next }
        feedback += 1
        home.persist()
    }
    private func hide(_ item: Entity) {
        withAnimation(motion) {
            home.layout.styles[item.id,default:TileStyle()].hidden = true
            lastHidden = item.id
        }
        feedback += 1
        home.persist()
    }
    private func move(_ payload: String, onto target: Entity) -> Bool {
        let prefix = dragKey + "|"
        guard arranging, payload.hasPrefix(prefix) else { return false }
        let id = String(payload.dropFirst(prefix.count))
        guard let source = home.entities[id], id != target.id, area(source) == area(target) else { return false }
        var order = home.layout.order
        guard let a = order.firstIndex(of:id), let b = order.firstIndex(of:target.id) else { return false }
        order.remove(at:a)
        order.insert(id,at:b)
        withAnimation(motion) { home.layout.order = order }
        feedback += 1
        home.persist()
        return true
    }
    private func area(_ e: Entity) -> String { home.area(e) }
    var body: some View {
        let all: [Entity] = (pendingSelection || (home.online && !home.registryReady)) ? [] : home.items.filter { !$0.style.hidden && $0.domain != "automation" }
        let used = Set(all.map(area))
        let areas = home.roomNames.filter { used.contains($0) || home.layout.added.contains($0) } + (all.contains { area($0) == "Sin ambiente" } ? ["Sin ambiente"] : [])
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
                if home.online && !home.registryReady {
                    ProgressView("Organizando ambientes…")
                } else if pendingSelection && home.online {
                    Button("Elegir dispositivos") { home.panel = .selection }.buttonStyle(.glassProminent).disabled(!home.registryReady)
                } else if all.isEmpty && areas.isEmpty && (home.online || home.demo) {
                    Button("Elegir qué mostrar") { home.panel = .selection }.buttonStyle(.glassProminent)
                } else if all.isEmpty && areas.isEmpty {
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
                    if !scenes.isEmpty && !arranging {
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
        .safeAreaInset(edge:.bottom) {
            if arranging {
                HStack(spacing:14) {
                    if let id = lastHidden {
                        Button {
                            withAnimation(motion) { home.layout.styles[id,default:TileStyle()].hidden = false; lastHidden = nil }
                            home.persist()
                        } label: { Label("Deshacer",systemImage:"arrow.uturn.backward") }
                    } else {
                        Text("Arrastrá para ordenar").font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    Button("Listo") { arrange(false) }.buttonStyle(.glassProminent)
                }.padding(10).padding(.leading,8).glassEffect().padding(.horizontal,16).padding(.bottom,6)
            }
        }
        .sensoryFeedback(.impact(weight:.light),trigger:feedback)
        .onChange(of:home.page) { _,_ in arrange(false) }
        .onChange(of:home.panel) { _,panel in if panel != nil { arrange(false) } }
        .onChange(of:home.demo) { _,_ in room = ""; query = ""; selected = nil; arrange(false) }
        .onChange(of:home.address) { _,_ in room = ""; query = ""; selected = nil; arrange(false) }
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
            AccessoryGrid {
                ForEach(list) { item in
                    AccessoryTile(item:item, pinned:pins.contains(item.id), arranging:arranging,
                                  dragValue:dragKey + "|" + item.id,
                                  start:{ arrange(true) }, details:{ selected = item },
                                  edit:{ editing = item }, resize:{ resize(item) },
                                  hide:{ hide(item) }, pin:{ toggleFavorite(item.id); feedback += 1 },
                                  place:{ move($0,onto:item) })
                        .layoutValue(key:TileWidth.self,value:item.style.size == 2)
                }
            }
        }
    }
}

private struct TileWidth: LayoutValueKey { static let defaultValue = false }

private struct AccessoryGrid: SwiftUI.Layout {
    private func frames(_ width: CGFloat,_ children: Subviews) -> [CGRect] {
        let gap: CGFloat = 12
        let columns = max(1,min(4,Int((width + gap) / 150)))
        let unit = max(1,(width - CGFloat(columns - 1) * gap) / CGFloat(columns))
        var column = 0
        var y: CGFloat = 0
        var height: CGFloat = 0
        var result = [CGRect]()
        for child in children {
            let span = child[TileWidth.self] ? min(2,columns) : 1
            if column + span > columns {
                y += height + gap; height = 0; column = 0
            }
            let w = CGFloat(span) * (unit + gap) - gap
            let h = child.sizeThatFits(ProposedViewSize(width:w,height:nil)).height
            result.append(CGRect(x:CGFloat(column) * (unit + gap),y:y,width:w,height:h))
            height = max(height,h)
            column += span
        }
        return result
    }
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize {
        let proposed = proposal.width ?? 340
        let w = proposed.isFinite ? max(0,proposed) : 340
        return CGSize(width:w,height:frames(w,subviews).map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect,proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) {
        for (view,rect) in zip(subviews,frames(bounds.width,subviews)) {
            view.place(at:CGPoint(x:bounds.minX + rect.minX,y:bounds.minY + rect.minY),
                       anchor:.topLeading,proposal:ProposedViewSize(rect.size))
        }
    }
}

private struct AccessoryTile: View {
    @EnvironmentObject var home: Home
    @Environment(\.accessibilityReduceMotion) var reduce
    let item: Entity
    let pinned: Bool
    let arranging: Bool
    let dragValue: String
    let start: () -> Void
    let details: () -> Void
    let edit: () -> Void
    let resize: () -> Void
    let hide: () -> Void
    let pin: () -> Void
    let place: (String) -> Bool
    @State private var target = false
    @State private var rocking = false
    private var wide: Bool { item.style.size == 2 }
    private var compact: Bool { item.style.size == 0 }
    private var enabled: Bool { item.available && (home.online || home.demo) && !home.busy.contains(item.id) }
    private var accent: Color {
        switch item.domain {
        case "light": return .orange
        case "climate": return .blue
        case "cover": return .indigo
        default: return .teal
        }
    }
    private var symbol: some View {
        Image(systemName:item.icon).font(.system(size:wide ? 26 : 21,weight:.medium))
            .foregroundStyle(item.active ? accent : Color.white.opacity(0.86))
            .contentTransition(.symbolEffect(.replace))
            .frame(width:44,height:44)
            .background(item.active ? accent.opacity(0.14) : Color.white.opacity(0.1),in:Circle())
    }
    private var text: some View {
        VStack(alignment:.leading,spacing:3) {
            Text(item.name).font(wide ? .title3.bold() : .subheadline.bold()).lineLimit(1)
            if !compact {
                Text(item.subtitle).font(.footnote.weight(.medium)).lineLimit(1).opacity(0.65)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func tap(_ icon: Bool) {
        guard !arranging else { return }
        if icon && item.toggleable {
            guard enabled else { return }
            home.call(item,item.active ? "turn_off" : "turn_on")
        } else { details() }
    }
    private func interaction(_ icon: Bool) -> some Gesture {
        LongPressGesture(minimumDuration:0.42,maximumDistance:12)
            .exclusively(before:TapGesture())
            .onEnded { event in
                switch event {
                case .first(true): start()
                case .second: tap(icon)
                default: break
                }
            }
    }
    @ViewBuilder private var iconView: some View {
        if arranging { symbol }
        else {
            symbol.contentShape(Rectangle()).gesture(interaction(true))
                .accessibilityLabel(item.toggleable ? (item.active ? "Apagar " : "Encender ") + item.name : item.name)
                .accessibilityAddTraits(.isButton).accessibilityAction { tap(true) }
                .accessibilityAction(named:"Editar casa") { start() }
        }
    }
    @ViewBuilder private var titleView: some View {
        if arranging { text }
        else {
            text.contentShape(Rectangle()).gesture(interaction(false))
                .accessibilityElement(children:.combine).accessibilityAddTraits(.isButton)
                .accessibilityAction { details() }.accessibilityAction(named:"Editar casa") { start() }
        }
    }
    private var face: some View {
        Group {
            if wide || compact {
                HStack(spacing:9) { iconView; titleView }
            } else {
                VStack(alignment:.leading,spacing:9) {
                    HStack {
                        iconView
                        Spacer()
                        if home.busy.contains(item.id) { ProgressView().controlSize(.small) }
                        else if pinned && !arranging { Image(systemName:"star.fill").font(.caption2).opacity(0.6) }
                    }
                    titleView
                }
            }
        }
        .padding(.horizontal,compact ? 10 : 15)
        .padding(.vertical,compact ? 11 : wide ? 24 : 15)
        .padding(.trailing,arranging && (compact || wide) ? 18 : 0)
        .frame(maxWidth:.infinity,alignment:.leading)
        .foregroundStyle(item.active ? Color.black : Color.white)
        .background {
            RoundedRectangle(cornerRadius:24,style:.continuous)
                .fill(item.active ? Color.white.opacity(0.96) : Color.white.opacity(0.13))
                .overlay { RoundedRectangle(cornerRadius:24).stroke(target ? Color.mint : Color.white.opacity(0.17),lineWidth:target ? 3 : 1) }
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration:0.42) { if !arranging { start() } }
                .allowsHitTesting(!arranging)
        }
        .animation(reduce ? nil : .easeInOut(duration:0.2),value:item.active)
    }
    private func badge(_ icon: String,_ label: String,_ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:12,weight:.bold)).foregroundStyle(.white)
                .frame(width:27,height:27).background(Color(white:0.19),in:Circle())
                .overlay { Circle().stroke(.white.opacity(0.28)) }.shadow(radius:3,y:1)
                .frame(width:40,height:40).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
    var body: some View {
        Group {
            if arranging {
                face.contentShape(RoundedRectangle(cornerRadius:24))
                    .onTapGesture { edit() }
                    .draggable(dragValue) {
                        Label(item.name,systemImage:item.icon).padding().background(.regularMaterial,in:Capsule())
                    }
                    .dropDestination(for:String.self) { values,_ in
                        guard let value = values.first else { return false }
                        return place(value)
                    } isTargeted: { target = $0 }
                    .overlay(alignment:.topLeading) { badge("minus","Ocultar " + item.name,hide).offset(x:-9,y:-9) }
                    .overlay(alignment:.topTrailing) { badge(pinned ? "star.fill" : "star",pinned ? "Quitar de favoritos" : "Agregar a favoritos",pin).offset(x:9,y:-9) }
                    .overlay(alignment:.bottomTrailing) {
                        badge(wide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right","Cambiar tamaño",resize).offset(x:9,y:9)
                    }
            } else { face }
        }
        .scaleEffect(target && arranging ? 1.025 : 1)
        .rotationEffect(.degrees(arranging && !reduce ? (rocking ? 0.85 : -0.85) : 0))
        .task(id:arranging && !reduce) {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { rocking = false }
            guard arranging && !reduce else { return }
            let phase = Double(item.id.utf8.reduce(0) { $0 + Int($1) } % 5)
            try? await Task.sleep(for:.milliseconds(Int(phase * 17) + 15))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration:0.115 + phase * 0.008).repeatForever(autoreverses:true)) { rocking = true }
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
                Section("Klein Domótica · 1.1") {
                    Text("Tocá el ícono para encender o apagar y el nombre para abrir controles. Mantené apretada una tarjeta para editar. Arrastrala sobre otra del mismo ambiente para moverla. Usá la esquina inferior para cambiar el tamaño.")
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
