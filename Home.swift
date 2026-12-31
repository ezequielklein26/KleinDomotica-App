import SwiftUI
import Security
import Network

typealias Object = [String: Any]

struct Entity: Identifiable {
    let id: String
    var state: String
    var attrs: Object
    var domain: String { String(id.prefix { $0 != "." }) }
    var style = TileStyle()
    var name: String { style.name ?? attrs["friendly_name"] as? String ?? id }
    var active: Bool { ["on","open","opening","playing","heat","cool","auto","dry","fan_only"].contains(state) }
    var available: Bool { state != "unavailable" }
    var toggleable: Bool { ["light","switch","fan","input_boolean","automation","humidifier"].contains(domain) }
    var icon: String {
        style.icon ?? ["light":"lightbulb.fill","switch":"power","climate":"thermometer.medium","fan":"fan.fill",
         "cover":"window.shade.closed","camera":"video.fill","binary_sensor":"sensor.fill","sensor":"waveform.path.ecg",
         "scene":"sparkles","script":"play.fill","automation":"clock.fill","lock":"lock.fill","media_player":"speaker.wave.2.fill",
         "person":"person.fill","weather":"cloud.sun.fill","vacuum":"circle.dotted","button":"button.horizontal.fill"][domain] ?? "square.grid.2x2.fill"
    }
    var subtitle: String {
        if domain == "scene" || domain == "script" { return available ? "Ejecutar" : "Sin conexión" }
        let label = ["on":"Activo","off":"Apagado","open":"Abierto","closed":"Cerrado","locked":"Cerrado","unlocked":"Abierto","unavailable":"Sin conexión","unknown":"Sin datos","heat":"Calor","cool":"Frío","home":"En casa","not_home":"Fuera"][state] ?? state
        if domain == "climate", let t = attrs["temperature"] as? NSNumber { return label + " · " + t.stringValue + "°" }
        return label + (attrs["unit_of_measurement"] as? String ?? "")
    }
}

struct Credentials: Codable {
    let address: String
    let token: String
    static let key: Object = [kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"Klein.HA", kSecAttrAccount as String:"connection"]
    static func read() -> Self? {
        var q = key
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from:data)
    }
    func save() throws {
        let fields: Object = [kSecValueData as String:try JSONEncoder().encode(self),
                              kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(Self.key as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(Self.key.merging(fields) { _, b in b } as CFDictionary, nil)
        }
        if status != errSecSuccess { throw Issue("No se pudo guardar en el llavero.") }
    }
    var endpoint: URL? {
        guard var c = URLComponents(string:address), let host = c.host?.lowercased(), !host.isEmpty,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
              ["","/"].contains(c.path) else { return nil }
        switch c.scheme?.lowercased() {
        case "https": c.scheme = "wss"
        case "http":
            let ip = host.split(separator:".").compactMap { UInt8($0) }
            let local = IPv4Address(host) != nil && ip.count == 4 &&
              (ip[0] == 10 || (ip[0] == 192 && ip[1] == 168) || (ip[0] == 172 && (16...31).contains(ip[1])))
            guard local || host.hasSuffix(".local") else { return nil }
            c.scheme = "ws"
        default: return nil
        }
        c.path = "/api/websocket"
        return c.url
    }
}

struct Issue: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

@MainActor final class Home: ObservableObject {
    @Published var entities: [String:Entity] = [:]
    @Published var rooms: [String:String] = [:]
    @Published var online = false
    @Published var connecting = false
    @Published var demo = false
    @Published var notice = ""
    @Published var error: String?
    @Published var address = Credentials.read()?.address ?? ""
    @Published var page = 0
    @Published var panel: Panel?
    @Published var layout = Layout()
    @Published var registryReady = false
    @Published private(set) var technical = Set<String>()
    func basic(_ e: Entity) -> Bool {
        guard !technical.contains(e.id), e.available else { return false }
        return ["light","switch","cover","climate","fan","scene","automation"].contains(e.domain)
    }
    @Published var importedRooms = Set<String>()
    var scope: String { demo ? "demo" : address }
    func loadLayout() {
        layout = (try? JSONDecoder().decode(Layout.self,from:UserDefaults.standard.data(forKey:"layout." + scope) ?? Data())) ?? Layout()
    }
    func persist() {
        guard !scope.isEmpty else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(layout),forKey:"layout." + scope)
    }
    func decorated(_ item: Entity) -> Entity {
        var e = item
        e.style = layout.styles[item.id] ?? TileStyle()
        return e
    }
    var items: [Entity] {
        let known = Set(layout.order)
        return layout.order.compactMap { entities[$0] }.map(decorated) +
            entities.values.filter { !known.contains($0.id) }.sorted { $0.id < $1.id }.map(decorated)
    }
    var roomNames: [String] {
        let visible = importedRooms.union(rooms.values).union(layout.added).union(layout.roomOrder).subtracting(layout.removed).subtracting(["","Sin ambiente"])
        return layout.roomOrder.filter { visible.contains($0) } + visible.subtracting(layout.roomOrder).sorted()
    }
    func remember() {
        guard demo || online else { return }
        var next = layout
        next.roomOrder = roomNames
        let known = Set(next.order)
        for item in entities.values.filter({ !known.contains($0.id) }).sorted(by:{ $0.name < $1.name }) {
            next.order.append(item.id)
            if next.selectionComplete == true && !demo {
                next.styles[item.id,default:TileStyle()].hidden = next.autoBasics == false || !basic(item)
            }
        }
        for (id,room) in rooms where next.styles[id]?.room == nil {
            next.styles[id,default:TileStyle()].room = room
        }
        if next != layout { layout = next; persist() }
    }
    func area(_ e: Entity) -> String {
        let raw = layout.styles[e.id]?.room ?? rooms[e.id] ?? ""
        return raw.isEmpty || layout.removed.contains(raw) ? "Sin ambiente" : raw
    }
    func changeRoom(_ old: String, to new: String) {
        if !new.isEmpty { layout.added.insert(new); layout.removed.remove(new) }
        if let index = layout.roomOrder.firstIndex(of:old) {
            if new.isEmpty { layout.roomOrder.remove(at:index) } else { layout.roomOrder[index] = new }
        } else if !new.isEmpty { layout.roomOrder.append(new) }
        if !old.isEmpty && old != new {
            for id in Set(entities.keys).union(layout.styles.keys).union(rooms.keys) {
                if (layout.styles[id]?.room ?? rooms[id]) == old {
                    layout.styles[id,default:TileStyle()].room = new
                }
            }
            layout.added.remove(old)
            layout.removed.insert(old)
        }
        persist()
    }
    @Published var house = "Mi casa"
    private var socket: URLSessionWebSocketTask?
    private var worker: Task<Void,Never>?
    private var sequence = 100
    private var areas = [String:String]()
    private var devices = [String:String]()
    private var registry = [Object]()
    private var lastReply = Date()
    private var registryTimer: Task<Void,Never>?
    private var pending = [Int:String]()
    @Published var busy = Set<String>()

    func stop() {
        worker?.cancel()
        registryTimer?.cancel()
        socket?.cancel(with:.goingAway, reason:nil)
        socket = nil
        online = false
        connecting = false
        pending.removeAll()
        self.roomRequests.removeAll()
        busy.removeAll()
    }
    func clear() {
        stop()
        demo = false
        registryReady = false; technical = []
        importedRooms = []; layout = Layout()
        entities = [:]; rooms = [:]; areas = [:]; devices = [:]; registry = []
        house = "Mi casa"; notice = ""
    }
    func forget() {
        let result = SecItemDelete(Credentials.key as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { error = "No se pudo borrar la conexión."; return }
        clear()
        address = ""
    }
    func resume() {
        guard !demo, !online, !connecting, let saved = Credentials.read() else { return }
        connect(saved, replace:false)
    }
    func connect(_ auth: Credentials, replace: Bool) {
        guard let url = auth.endpoint, !auth.token.isEmpty else {
            error = "Ingresá el token y la URL base con https:// o una dirección local con http:// y su puerto."
            return
        }
        clear()
        connecting = true
        worker = Task { [weak self] in
            guard let self else { return }
            var initial = replace
            while !Task.isCancelled {
                self.connecting = true
                let ws = URLSession.shared.webSocketTask(with:url)
                ws.maximumMessageSize = 32 * 1024 * 1024
                self.socket = ws
                ws.resume()
                let watchdog = Task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for:.seconds(15))
                        guard !Task.isCancelled, self.socket === ws else { return }
                        if !self.online || Date().timeIntervalSince(self.lastReply) > 45 {
                            ws.cancel(with:.goingAway, reason:nil)
                            return
                        }
                        try? await Self.send(["id":self.next(),"type":"ping"], ws)
                    }
                }
                do {
                    guard try await Self.receive(ws)["type"] as? String == "auth_required" else { throw Issue("El servidor no parece ser Home Assistant.") }
                    try await Self.send(["type":"auth","access_token":auth.token],ws)
                    guard try await Self.receive(ws)["type"] as? String == "auth_ok" else { throw Issue("Token rechazado. Revisalo en Ajustes.") }
                    try await Self.send(["id":1,"type":"subscribe_events","event_type":"state_changed"],ws)
                    try await Self.send(["id":2,"type":"get_states"],ws)
                    try await Self.send(["id":3,"type":"get_config"],ws)
                    try await self.loadRooms(ws)
                    for event in ["area","device","entity"] {
                        try await Self.send(["id":self.next(),"type":"subscribe_events","event_type":event + "_registry_updated"],ws)
                    }
                    while !Task.isCancelled {
                        let msg = try await Self.receive(ws)
                        try Task.checkCancellation()
                        self.lastReply = Date()
                        try self.process(msg)
                        if msg["id"] as? Int == 2 {
                            if initial {
                                try auth.save()
                                self.address = auth.address
                                initial = false
                                self.panel = nil
                                self.page = 0
                            }
                            self.loadLayout()
                            self.connecting = false
                            self.online = true
                            if self.registryReady { self.remember() }
                            self.notice = ""
                        }
                    }
                } catch {
                    watchdog.cancel()
                    ws.cancel(with:.goingAway, reason:nil)
                    guard !Task.isCancelled else { return }
                    self.socket = nil
                    self.online = false
                    self.connecting = false
                    self.pending.removeAll()
                    self.roomRequests.removeAll()
                    self.busy.removeAll()
                    if initial || error is Issue {
                        self.error = (error as? Issue)?.message ?? "No se pudo conectar. Revisá la dirección, el puerto, la red local y el certificado."
                        self.notice = "Sin conexión"
                        return
                    }
                    self.notice = "Sin conexión · Reintentando…"
                    try? await Task.sleep(for:.seconds(5))
                }
                watchdog.cancel()
            }
        }
    }
    private func next() -> Int { sequence += 1; return sequence }
    private var roomRequests = [Int:String]()
    private func loadRooms(_ ws: URLSessionWebSocketTask) async throws {
        for kind in ["area","device","entity"] {
            try Task.checkCancellation()
            let n = next()
            roomRequests[n] = kind
            try await Self.send(["id":n,"type":"config/\(kind)_registry/list"],ws)
        }
    }
    static func send(_ obj: Object, _ ws: URLSessionWebSocketTask) async throws {
        let data = try JSONSerialization.data(withJSONObject:obj)
        try await ws.send(.string(String(decoding:data,as:UTF8.self)))
    }
    static func receive(_ ws: URLSessionWebSocketTask) async throws -> Object {
        let data: Data
        switch try await ws.receive() {
        case .data(let d): data = d
        case .string(let s): data = Data(s.utf8)
        @unknown default: throw Issue("Respuesta desconocida.")
        }
        return try JSONSerialization.jsonObject(with:data) as? Object ?? [:]
    }
    private func parse(_ obj: Object) -> Entity? {
        guard let id = obj["entity_id"] as? String, let value = obj["state"] as? String else { return nil }
        return Entity(id:id,state:value,attrs:obj["attributes"] as? Object ?? [:])
    }
    private func process(_ msg: Object) throws {
        let n = msg["id"] as? Int ?? -1
        if let event = msg["event"] as? Object {
            if n == 1, let data = event["data"] as? Object, let key = data["entity_id"] as? String {
                let isNew = entities[key] == nil
                entities[key] = (data["new_state"] as? Object).flatMap(parse)
                if isNew && registryReady { remember() }
            } else if let ws = socket {
                registryTimer?.cancel()
                registryTimer = Task {
                    try? await Task.sleep(for:.milliseconds(800))
                    guard !Task.isCancelled else { return }
                    try? await loadRooms(ws)
                }
            }
            return
        }
        if let key = pending.removeValue(forKey:n) {
            busy.remove(key)
            if msg["success"] as? Bool != true { error = "Home Assistant rechazó la acción. Revisá los permisos y el dispositivo." }
            return
        }
        let rows = msg["result"] as? [Object]
        if n == 1 && msg["success"] as? Bool != true { throw Issue("No se pudo activar la actualización en vivo.") }
        if n == 2 {
            guard let rows else { throw Issue("No se pudieron leer los dispositivos.") }
            entities = Dictionary(rows.compactMap(parse).map { ($0.id,$0) },uniquingKeysWith:{ _,b in b })
        }
        if n == 3 { house = (msg["result"] as? Object)?["location_name"] as? String ?? "Mi casa" }
        if let kind = roomRequests.removeValue(forKey:n) {
            let rows = rows ?? []
            switch kind {
            case "area":
                areas.removeAll()
                for row in rows { if let id = row["area_id"] as? String { areas[id] = row["name"] as? String } }
            case "device":
                devices.removeAll()
                for row in rows { if let id = row["id"] as? String { devices[id] = row["area_id"] as? String } }
            default:
                registry = rows
                technical = Set(rows.compactMap { row -> String? in
                    guard row["entity_category"] is String || row["hidden_by"] is String ||
                          row["disabled_by"] is String else { return nil }
                    return row["entity_id"] as? String
                })
            }
            var result = [String:String]()
            for row in registry {
                if let id = row["entity_id"] as? String,
                   let area = row["area_id"] as? String ?? devices[row["device_id"] as? String ?? ""] {
                    result[id] = areas[area]
                }
            }
            importedRooms = Set(areas.values)
            rooms = result
            if roomRequests.isEmpty {
                remember()
                registryReady = true
            }
        }
    }
    func call(_ item: Entity, _ service: String, _ args: Object = [:]) {
        if demo {
            if item.domain == "scene" {
                for (id,value) in item.attrs["demo_actions"] as? [String:String] ?? [:] { entities[id]?.state = value }
                notice = "Escena simulada · " + item.name
                return
            }
            var copy = item
            copy.state = ["turn_on":"on","turn_off":"off","open_cover":"open","close_cover":"closed"][service] ?? args["hvac_mode"] as? String ?? item.state
            copy.attrs.merge(args) { _,b in b }
            if let pct = args["brightness_pct"] as? Double { copy.attrs["brightness"] = pct * 2.55 }
            entities[item.id] = copy
            return
        }
        guard online, let ws = socket, !busy.contains(item.id), item.available else { return }
        let n = next()
        pending[n] = item.id
        busy.insert(item.id)
        Task {
            do {
                try await Self.send(["id":n,"type":"call_service","domain":item.domain,"service":service,
                                     "target":["entity_id":item.id],"service_data":args],ws)
            } catch { ws.cancel(with:.goingAway, reason:nil) }
        }
    }
    func preview() {
        clear()
        demo = true
        loadLayout()
        panel = nil
        house = "Casa Klein"
        let samples: [(String,String,String,String,Object)] = [
            ("automation.noche","Luces al anochecer","on","Living",[:]),("scene.cine","Cine","unknown","Living",[:]),("scene.salir","Me voy","unknown","Entrada",[:]),
            ("light.sillon","Sillón","on","Living",["brightness":180]),
            ("cover.roller","Roller","open","Living",["supported_features":11]),
            ("climate.split","Aire","cool","Living",["temperature":23.0,"hvac_modes":["off","cool","heat"]]),
            ("light.mesa","Mesa","off","Living",[:]),("light.isla","Isla","on","Cocina",[:]),
            ("sensor.temp","Temperatura","22.5","Cocina",["unit_of_measurement":"°C"]),
            ("switch.riego","Riego","off","Jardín",[:]),("light.parque","Parque","on","Jardín",[:])]
        for (id,name,state,room,attrs) in samples {
            entities[id] = Entity(id:id,state:state,attrs:attrs.merging(["friendly_name":name]) { _,b in b })
            rooms[id] = room
        }
        remember()
        page = 0
    }
}
