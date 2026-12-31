import SwiftUI

struct Composer: View {
    @EnvironmentObject var home: Home
    @Environment(\.dismiss) var dismiss
    let automatic: Bool
    @State private var name = ""
    @State private var hour = Date()
    @State private var choices = [String:String]()
    @State private var saving = false
    @State private var problem = ""
    @State private var confirm = false
    @State private var identifier = UUID().uuidString.lowercased()
    private var time: String {
        let parts = Calendar.current.dateComponents([.hour,.minute],from:hour)
        return String(format:"%02d:%02d:00",parts.hour ?? 0,parts.minute ?? 0)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre",text:$name)
                    if automatic { DatePicker("Todos los días",selection:$hour,displayedComponents:.hourAndMinute) }
                } footer: {
                    Text(home.demo ? "Simulación temporal. No se ejecutan horarios." : automatic ? "Se activará todos los días según la hora de Home Assistant. Requiere permisos de administración." : "Se guardará en Home Assistant. Requiere permisos de administración.")
                }
                Section("Elegí qué equipos cambiar") {
                    ForEach(home.items.filter { ["switch","light","input_boolean","fan"].contains($0.domain) && !$0.style.hidden }) { item in
                        Picker(selection:Binding(get:{ choices[item.id] ?? "" },set:{ choices[item.id] = $0.isEmpty ? nil : $0 })) {
                            Text("Sin cambios").tag("")
                            Text("Encender").tag("on")
                            Text("Apagar").tag("off")
                        } label: {
                            VStack(alignment:.leading) {
                                Text(item.name)
                                Text(home.area(item)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(automatic ? "Nueva automatización" : "Nueva escena")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Guardar") { confirm = true }.disabled(choices.isEmpty || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (!home.demo && !home.online))
                }
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving)
            .confirmationDialog(home.demo ? "Crear en demostración" : "Guardar en Home Assistant",isPresented:$confirm,titleVisibility:.visible) {
                Button(automatic ? "Activar a las " + time : "Crear escena") { Task { await save() } }
            }
            .alert("No se pudo guardar",isPresented:Binding(get:{ !problem.isEmpty },set:{ if !$0 { problem = "" } })) {
                Button("Aceptar") { problem = "" }
            } message: { Text(problem) }
        }
    }
    @MainActor private func save() async {
        saving = true
        defer { saving = false }
        let domain = automatic ? "automation" : "scene"
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        if home.demo {
            let id = domain + "." + identifier
            home.entities[id] = Entity(id:id,state:automatic ? "on" : "unknown",attrs:["friendly_name":title,"demo_actions":choices])
            home.remember()
        } else {
            guard let credentials = Credentials.read(), credentials.address == home.address,
                  let base = URL(string:credentials.address), home.online else { problem = "Revisá la conexión."; return }
            var body: Object = ["name":title,"entities":choices]
            if automatic {
                let actions: [Object] = choices.keys.sorted().map { key in
                    let domainName = String(key.prefix { $0 != "." })
                    return ["action":domainName + (choices[key] == "on" ? ".turn_on" : ".turn_off"),"target":["entity_id":key]]
                }
                body = ["alias":title,"triggers":[["trigger":"time","at":time]],"conditions":[],"actions":actions,"mode":"single"]
            }
            var request = URLRequest(url:base.appendingPathComponent("api/config/" + domain + "/config/" + identifier))
            request.httpMethod = "POST"
            request.setValue("Bearer " + credentials.token,forHTTPHeaderField:"Authorization")
            request.setValue("application/json",forHTTPHeaderField:"Content-Type")
            request.timeoutInterval = 20
            do {
                request.httpBody = try JSONSerialization.data(withJSONObject:body)
                let (data,response) = try await URLSession.shared.data(for:request)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let json = try JSONSerialization.jsonObject(with:data) as? Object, json["result"] as? String == "ok" else {
                    problem = "Home Assistant no confirmó el guardado. Verificá los permisos de administrador y la configuración de escenas y automatizaciones."
                    return
                }
            } catch { problem = "No llegó la confirmación. Revisá Home Assistant antes de volver a intentar."; return }
        }
        home.page = automatic ? 1 : 0
        dismiss()
    }
}
