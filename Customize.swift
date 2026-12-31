import SwiftUI

enum Panel: String, Identifiable {
    case settings, order, rooms, devices, scene, automation
    var id: String { rawValue }
}
struct TileStyle: Codable, Equatable {
    var name: String?
    var room: String?
    var icon: String?
    var size = 1
    var hidden = false
}
struct Layout: Codable, Equatable {
    var order = [String]()
    var roomOrder = [String]()
    var favorites = Set<String>()
    var styles = [String:TileStyle]()
    var added = Set<String>()
    var removed = Set<String>()
}

struct MoreMenu: View {
    @EnvironmentObject var home: Home
    var body: some View {
        Menu {
            Group {
                Button("Agregar ambiente",systemImage:"plus.rectangle.on.rectangle") { home.panel = .rooms }
                Button("Agregar escena",systemImage:"sparkles") { home.panel = .scene }
                Button("Agregar automatización",systemImage:"clock.badge.plus") { home.panel = .automation }
                Divider()
                Button("Ordenar casa",systemImage:"arrow.up.arrow.down") { home.panel = .order }
                Button("Dispositivos y ocultos",systemImage:"eye") { home.panel = .devices }
            }.disabled(!home.demo && !home.online)
            Button("Configuración",systemImage:"gearshape") { home.panel = .settings }
        } label: {
            Image(systemName:"ellipsis").font(.title3.bold()).frame(width:44,height:44).glassEffect(in:.circle)
        }.accessibilityLabel("Más opciones").tint(.white)
    }
}

struct Rooms: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var old = ""
    @State private var removing = ""
    var body: some View {
        let value = name.trimmingCharacters(in:.whitespacesAndNewlines)
        NavigationStack {
            Form {
                Section(old.isEmpty ? "Nuevo ambiente" : "Renombrar " + old) {
                    TextField("Nombre del ambiente",text:$name)
                    Button(old.isEmpty ? "Agregar" : "Guardar") {
                        home.changeRoom(old,to:value); old = ""; name = ""
                    }.disabled(value.isEmpty || value == "Sin ambiente" || home.roomNames.contains(value))
                    if !old.isEmpty { Button("Cancelar edición") { old = ""; name = "" } }
                }
                Section {
                    ForEach(home.roomNames,id:\.self) { room in
                        HStack {
                            Text(room)
                            Spacer()
                            Button { old = room; name = room } label: { Image(systemName:"pencil") }
                            Button(role:.destructive) { removing = room } label: { Image(systemName:"trash") }
                        }.buttonStyle(.borderless)
                    }
                } footer: { Text("Estos cambios se guardan en Klein en este dispositivo. Para mover equipos, usá Dispositivos y ocultos.") }
            }.navigationTitle("Ambientes")
                .toolbar { Button("Listo") { dismiss() } }
                .confirmationDialog("Los equipos pasarán a Sin ambiente.",isPresented:Binding(get:{ !removing.isEmpty },set:{ if !$0 { removing = "" } }),titleVisibility:.visible) {
                    Button("Quitar ambiente",role:.destructive) { home.changeRoom(removing,to:""); old = ""; name = "" }
                }
        }
    }
}

struct Devices: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    @State private var query = ""
    @State private var hidden = false
    var body: some View {
        NavigationStack {
            List {
                Toggle("Solo ocultos",isOn:$hidden)
                ForEach(home.items.filter { (!hidden || $0.style.hidden) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)) }) { e in
                    NavigationLink {
                        TileEditor(item:e)
                    } label: {
                        HStack {
                            Image(systemName:e.icon).frame(width:30).foregroundStyle(.mint)
                            VStack(alignment:.leading) {
                                Text(e.name)
                                Text(home.area(e)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if e.style.hidden { Image(systemName:"eye.slash") }
                        }
                    }
                }
            }.searchable(text:$query).navigationTitle("Dispositivos")
                .toolbar { Button("Listo") { dismiss() } }
        }
    }
}

struct TileEditor: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    let item: Entity
    @State private var draft: TileStyle
    init(item: Entity) {
        self.item = item
        _draft = State(initialValue:item.style)
    }
    private let icons = ["lightbulb.fill","lamp.floor.fill","lamp.desk.fill","lamp.table.fill","lamp.ceiling.fill","light.recessed.fill","light.strip.2.fill","chandelier.fill","sun.max.fill","moon.stars.fill","power","powerplug.fill","switch.2","fan.fill","fan.ceiling.fill","snowflake","flame.fill","thermometer.medium","wind","drop.fill","humidity.fill","window.shade.closed","blinds.vertical.closed","door.left.hand.closed","lock.fill","video.fill","bell.fill","sensor.fill","tv.fill","speaker.wave.2.fill","music.note","sofa.fill","bed.double.fill","shower.fill","bathtub.fill","refrigerator.fill","washer.fill","sprinkler.and.droplets.fill","leaf.fill","water.waves","car.fill","house.fill","sparkles","bolt.fill","star.fill","heart.fill"]
    var body: some View {
        Form {
            Section {
                TextField(home.entities[item.id]?.name ?? item.id,text:Binding(get:{ draft.name ?? "" },set:{ draft.name = $0 }))
                Picker("Ambiente",selection:$draft.room) {
                    Text("Original de HA").tag(nil as String?)
                    Text("Sin ambiente").tag(Optional(""))
                    ForEach(home.roomNames,id:\.self) { name in Text(name).tag(Optional(name)) }
                }
                Toggle("Ocultar en Klein",isOn:$draft.hidden)
            } footer: { Text(item.id) }
            if !["automation","scene"].contains(item.domain) {
                Section("Tamaño de tarjeta") {
                    Picker("Tamaño",selection:$draft.size) {
                        Text("Chica").tag(0)
                        Text("Normal").tag(1)
                        Text("Grande").tag(2)
                    }.pickerStyle(.segmented)
                }
            }
            Section("Ícono") {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:46))],spacing:10) {
                    ForEach(icons,id:\.self) { icon in
                        Button { draft.icon = icon } label: {
                            Image(systemName:icon).font(.title3).frame(width:44,height:44)
                                .background(draft.icon == icon ? Color.mint.opacity(0.32) : Color.clear,in:Circle())
                        }.buttonStyle(.plain)
                    }
                }
                Button("Usar ícono original") { draft.icon = nil }
            }
            Button("Restablecer tarjeta") { draft = TileStyle() }
        }
        .navigationTitle("Editar dispositivo").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement:.confirmationAction) {
                Button("Guardar") {
                    let name = draft.name?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
                    draft.name = name.isEmpty ? nil : name
                    home.layout.styles[item.id] = draft
                    home.persist()
                    dismiss()
                }
            }
        }
    }
}

struct Routines: View {
    @EnvironmentObject var home: Home
    var body: some View {
        let list = home.items.filter { $0.domain == "automation" && !$0.style.hidden }
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Text("Automatizaciones").font(.largeTitle.bold()).minimumScaleFactor(0.65).lineLimit(1)
                    Spacer()
                    MoreMenu()
                }
                if home.demo { Text("Demostración").foregroundStyle(.orange) }
                if !home.online && !home.demo { Button("Abrir configuración") { home.panel = .settings }.buttonStyle(.glass) }
                else {
                    if list.isEmpty { Text("Todavía no hay automatizaciones visibles.").foregroundStyle(.secondary) }
                    ForEach(list) { item in
                        Toggle(isOn:Binding(get:{ item.active },set:{ home.call(item,$0 ? "turn_on" : "turn_off") })) {
                            Label(item.name,systemImage:item.icon)
                        }.padding(20).background(.thinMaterial,in:RoundedRectangle(cornerRadius:24))
                            .disabled(!item.available || home.busy.contains(item.id))
                    }
                    Button("Agregar automatización",systemImage:"plus") { home.panel = .automation }.buttonStyle(.glass)
                }
            }.padding(20)
        }.background { Wallpaper() }
    }
}

struct OrderEditor: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    @State private var room = ""
    var body: some View {
        let names = home.roomNames
        let devices = home.items.filter { home.area($0) == room }
        NavigationStack {
            List {
                Section("Ambientes") {
                    ForEach(names,id:\.self) { name in Text(name) }
                        .onMove { source,destination in
                            var copy = names
                            copy.move(fromOffsets:source,toOffset:destination)
                            home.layout.roomOrder = copy
                            home.persist()
                        }
                }
                Section("Dispositivos") {
                    Picker("Ambiente",selection:$room) {
                        Text("Elegir").tag("")
                        ForEach(names + ["Sin ambiente"],id:\.self) { name in Text(name).tag(name) }
                    }
                    ForEach(devices) { device in Label(device.name,systemImage:device.icon) }
                        .onMove { source,destination in
                            var ids = devices.map(\.id)
                            let original = Set(ids)
                            ids.move(fromOffsets:source,toOffset:destination)
                            var iterator = ids.makeIterator()
                            home.layout.order = home.layout.order.map { original.contains($0) ? iterator.next() ?? $0 : $0 }
                            home.persist()
                        }
                }
            }.environment(\.editMode,.constant(.active))
                .navigationTitle("Ordenar casa")
                .toolbar { Button("Listo") { dismiss() } }
        }
    }
}

import UniformTypeIdentifiers

struct LayoutFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let value: Layout
    init(_ layout: Layout) { value = layout }
    init(configuration: ReadConfiguration) throws {
        value = try JSONDecoder().decode(Layout.self,from:configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:try JSONEncoder().encode(value))
    }
}
struct BackupControls: View {
    @EnvironmentObject var home: Home
    @State private var exporting = false
    @State private var importing = false
    @State private var restored: Layout?
    var body: some View {
        Section {
            Button("Exportar diseño") { exporting = true }
            Button("Importar diseño") { importing = true }
        } header: { Text("Copia del diseño") } footer: {
            Text("Guardá una copia en Archivos. Incluye nombres, identificadores y preferencias de esta casa. El token queda en el llavero.")
        }
        .fileExporter(isPresented:$exporting,document:LayoutFile(home.layout),contentType:.json,defaultFilename:"Klein-Casa") { result in
            if case .failure = result { home.error = "No se pudo exportar." }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf:url)
                let value = try JSONDecoder().decode(Layout.self,from:data)
                guard value.order.count == Set(value.order).count, value.roomOrder.count == Set(value.roomOrder).count else { throw Issue("Duplicados") }
                restored = value
            } catch { home.error = "No se pudo leer el diseño de Klein." }
        }
        .confirmationDialog("¿Reemplazar el diseño de esta casa?",isPresented:Binding(get:{ restored != nil },set:{ if !$0 { restored = nil } }),titleVisibility:.visible) {
            Button("Reemplazar",role:.destructive) {
                if let restored { home.layout = restored; home.remember(); home.persist() }
            }
        }
    }
}
