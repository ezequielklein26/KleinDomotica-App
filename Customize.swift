import SwiftUI

enum Panel: String, Identifiable {
    case selection, settings, order, rooms, devices, scene, automation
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
    var selectionComplete: Bool?
    var autoBasics: Bool?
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
                Button("Elegir qué mostrar",systemImage:"checklist") { home.panel = .selection }.disabled(!home.registryReady && !home.demo)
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
        let list = home.items.filter { $0.domain == "automation" && !$0.style.hidden && (home.demo || home.layout.selectionComplete == true) }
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
        let devices = home.items.filter { !$0.style.hidden && home.area($0) == room }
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

struct AccessorySelection: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<String>()
    @State private var initial = Set<String>()
    @State private var search = ""
    @State private var showAll = false
    @State private var autoBasics = true
    @State private var started = false
    @State private var scope = ""

    private func label(_ e: Entity) -> String {
        if home.technical.contains(e.id) { return "Configuración o diagnóstico" }
        if !e.available { return "Sin conexión" }
        return ["light":"Luz","switch":"Interruptor","cover":"Cortina","fan":"Ventilador",
                "climate":"Clima","sensor":"Sensor","scene":"Escena","automation":"Automatización"][e.domain] ?? e.domain
    }
    private func save() {
        guard scope == home.scope else { dismiss(); return }
        var next = home.layout
        for item in home.items {
            let include = initial.contains(item.id) ? selected.contains(item.id) : (autoBasics && home.basic(item))
            next.styles[item.id,default:TileStyle()].hidden = !include
        }
        next.selectionComplete = true
        next.autoBasics = autoBasics
        home.layout = next
        home.persist()
        dismiss()
    }
    var body: some View {
        let items = home.items
        let visible = items.filter { item in
            if !search.isEmpty {
                return [item.name,item.id,home.area(item),label(item)].contains { $0.localizedCaseInsensitiveContains(search) }
            }
            return showAll || home.basic(item) || selected.contains(item.id)
        }
        let grouped = Dictionary(grouping:visible) { home.area($0) }
        let names = home.roomNames + ["Sin ambiente"]
        NavigationStack {
            List {
                Section {
                    Picker("Mostrar",selection:$showAll) {
                        Text("Básicos y elegidos").tag(false)
                        Text("Todos").tag(true)
                    }.pickerStyle(.segmented)
                    HStack {
                        Button("Solo básicos") {
                            selected = Set(items.filter { home.basic($0) }.map(\.id))
                            showAll = false
                        }
                        Spacer()
                        Button("Todos") { selected = Set(items.map(\.id)) }
                        Spacer()
                        Button("Ninguno") { selected.removeAll() }
                    }.buttonStyle(.borderless)
                    Toggle("Agregar nuevos básicos automáticamente",isOn:$autoBasics)
                } header: {
                    Text("\(selected.count) de \(items.count) seleccionados")
                } footer: {
                    Text("Elegí qué aparece en Klein. El buscador incluye todos los equipos. Los cambios no modifican Home Assistant.")
                }
                ForEach(names,id:\.self) { room in
                    if let group = grouped[room] {
                        groupSection(room,group)
                    }
                }
                if visible.isEmpty { Text("Probá con Todos o buscá por nombre.").foregroundStyle(.secondary) }
            }
            .navigationTitle("Elegir dispositivos")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text:$search,prompt:"Nombre, ambiente o tipo")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    if home.layout.selectionComplete == true || home.demo { Button("Cancelar") { dismiss() } }
                    else { Button("Ajustes") { home.panel = .settings } }
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Guardar (\(selected.count))") { save() }.disabled(!started || scope != home.scope)
                }
            }
        }
        .interactiveDismissDisabled(home.layout.selectionComplete != true && !home.demo)
        .onAppear {
            guard !started else { return }
            scope = home.scope
            autoBasics = home.layout.autoBasics ?? true
            initial = Set(items.map(\.id))
            let first = home.layout.selectionComplete != true && !home.demo
            selected = Set(items.filter { e in
                !e.style.hidden && (!first || home.basic(e) || home.layout.favorites.contains(e.id))
            }.map(\.id))
            started = true
        }
    }
    private func groupSection(_ room: String,_ items: [Entity]) -> some View {
        let ids = Set(items.map(\.id))
        let full = ids.isSubset(of:selected)
        return Section {
            ForEach(items) { item in
                Button {
                    if !selected.insert(item.id).inserted { selected.remove(item.id) }
                } label: {
                    HStack {
                        Image(systemName:item.icon).frame(width:28)
                        VStack(alignment:.leading) {
                            Text(item.name).foregroundStyle(.primary)
                            Text(label(item)).font(.caption).foregroundStyle(.secondary)
                            if showAll || !search.isEmpty { Text(item.id).font(.caption2).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Image(systemName:selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected.contains(item.id) ? Color.mint : Color.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        } header: {
            HStack {
                Text(room)
                Spacer()
                Button(full ? "Quitar visibles" : "Marcar visibles") {
                    if full { selected.subtract(ids) } else { selected.formUnion(ids) }
                }.textCase(nil)
            }
        }
    }
}
