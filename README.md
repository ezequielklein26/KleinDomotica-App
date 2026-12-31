# Klein Domótica

Cliente independiente en SwiftUI para Home Assistant. Usa Liquid Glass nativo, con destino mínimo iOS 26 y diseño pensado para iPhone con iOS 27.

## Primer inicio

1. Abrí Klein.xcodeproj en Xcode 26 o posterior. Para un iPhone con iOS 27 usá una versión de Xcode compatible con el equipo.
2. Elegí el esquema Klein y un simulador. Para instalar en un iPhone elegí tu equipo de firma en Signing & Capabilities y un identificador disponible.
3. Ejecutá con Run y tocá Explorar casa de prueba. La demo usa datos simulados.
4. Para conectar tu instalación abrí el menú de tres puntos y entrá en Configuración. Ingresá la URL base y un token de larga duración generado en Perfil → Seguridad de Home Assistant. Aceptá el permiso de red local.
5. Al conectarte por primera vez o actualizar desde 1.0, revisá la selección antes de mostrar la casa. Solo básicos preselecciona luces, interruptores, cortinas, clima, ventiladores, escenas y automatizaciones disponibles. Se omiten entidades técnicas cuando el servidor informa su categoría. La primera sugerencia respeta los ocultos e incluye favoritos visibles. Para empezar desde cero, tocá Ninguno y marcá un ambiente o equipos individuales. Guardar conserva el orden y las personalizaciones.
6. En el menú de tres puntos, Elegir qué mostrar permite revisar la selección. Todos permite buscar sensores, cámaras y otros equipos. Desactivá Agregar nuevos básicos automáticamente para aprobar cada incorporación. El filtro es visual y no limita los permisos del token.
7. Probá con una luz de ensayo. Tocar su ícono envía una orden real. Tocar el nombre abre los controles.

Usá HTTPS con certificado válido. En una red privada de confianza se admite HTTP con un host .local o una IPv4 privada, por ejemplo http://homeassistant.local:8123. En HTTP, el token viaja sin cifrar. No expongas ese puerto a internet. El acceso remoto requiere conectividad previa al servidor. No agregues tokens al código ni al repositorio.

## Personalización

La primera conexión consulta estados y registros de ambientes, dispositivos y entidades. Si faltan permisos de lectura de registros, algunos equipos aparecerán en Sin ambiente. La app escucha cambios en vivo mientras está activa. Al volver al primer plano vuelve a consultar el servidor.

- Mantené apretado el ícono o el nombre para iniciar la edición. Tocá una tarjeta para editar sus detalles o arrastrala sobre otra del mismo ambiente para reordenar. La esquina inferior derecha alterna entre tres tamaños. La estrella marca favoritos y el signo menos oculta el equipo. Deshacer recupera el último oculto. Tocá Listo para salir. Si activaste Reducir movimiento, las tarjetas se quedan quietas.
- En Dispositivos y ocultos podés volver a mostrar equipos ya integrados en Home Assistant. Los accesorios físicos se vinculan primero en Home Assistant.
- En Agregar ambiente podés crear, editar y quitar ambientes locales. Ordenar casa permite arrastrar ambientes y equipos. Las entidades nuevas se suman al final. Si una entidad desaparece, se conservan sus preferencias para cuando vuelva.
- La distribución se guarda en el dispositivo por URL de servidor y entity_id. Un cambio de entity_id se interpreta como un equipo nuevo. Al cambiar de URL o de teléfono, exportá primero el diseño desde Configuración y luego importalo en la nueva conexión. El JSON incluye nombres e identificadores. Mantenelo privado. Olvidar la casa borra la credencial y conserva el diseño local.
- Las automatizaciones aparecen en su propia pestaña. Las escenas tienen una fila separada. Los favoritos también aparecen en su ambiente.

## Alcance de la primera versión

Incluye encendido, brillo compatible, cortinas, modos de clima, temperatura objetivo, ejecución de escenas y scripts y activación de automatizaciones. Otras entidades se muestran en modo lectura, incluidas cámaras sin video. Crear escenas y automatizaciones diarias de encendido o apagado escribe en el servidor mediante las rutas internas de configuración de Home Assistant. Requiere permisos administrativos y una instalación compatible con la edición desde la interfaz. Estas rutas pueden cambiar entre versiones. La demo no programa acciones reales.

## Verificación en Mac

Ejecutá la compilación sin firma para simulador.

```sh
xcodebuild -project Klein.xcodeproj -scheme Klein -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Probá renombrar una luz en la demo, moverla a un ambiente nuevo, ocultar otra y cambiar el orden. Salí y entrá de nuevo a la demo. Comprobá también la exportación y restauración del diseño. Antes de distribuir, verificá el inicio de sesión, la reconexión, los permisos y la creación de escenas y automatizaciones en una instalación de ensayo.
