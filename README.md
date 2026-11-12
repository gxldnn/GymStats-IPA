# GymStats

App de iOS para registrar entrenamientos de gimnasio, ver el calendario de asistencia y analizar el progreso (pesos, 1RM estimado, volumen y récords). Uso personal, un solo usuario, todo en local (sin backend ni cuentas).

> **Para Claude (o cualquier asistente):** este archivo es el contexto vivo del proyecto. Léelo entero antes de tocar código. Al terminar cada cambio que te pida el usuario, **actualiza este README** (secciones afectadas + entrada nueva en el [Registro de cambios](#registro-de-cambios)). Si algo del código contradice este documento, manda el código: avisa al usuario y corrige el README.

---

## Resumen rápido

| | |
|---|---|
| Nombre | GymStats |
| Bundle ID | `com.gxldnn.gymstats` |
| Plataforma | iOS 18.0+, solo iPhone (`TARGETED_DEVICE_FAMILY: "1"`), solo vertical |
| UI | SwiftUI |
| Persistencia | SwiftData (`Workout`, `SetEntry`) + `@AppStorage` para ajustes |
| Gráficas | Swift Charts |
| Idioma | Español (`es_ES`), textos escritos directamente en las vistas (sin `Localizable.strings`) |
| Apariencia | Configurable: oscuro, claro o según el sistema (`appAppearance`) |
| Semana | Empieza en lunes (`Calendar.es`) |
| Generación del proyecto | XcodeGen (`project.yml`), Swift 5.0 |
| Dependencias externas | Ninguna |

---

## Qué hace la app

La app tiene 4 pestañas (`RootView` en `GymStatsApp.swift`):

### 1. Sesión (`HomeView.swift`)
- Saludo con el nombre del usuario (si lo ha puesto) y la fecha. La foto de perfil se muestra como avatar; la configuración está en su propia pestaña.
- Según el estado del día muestra:
  - **Entreno en curso** (`finished == false`): botón "Continuar".
  - **Entreno de hoy completado**: mensaje + opción de entrenar igualmente.
  - **Hoy toca X**: botón "Iniciar entrenamiento" con la rutina que corresponde.
  - **Hoy descansas**: mensaje + opción de entrenar igualmente con cualquier rutina.
- "Entrenar igualmente" (`manualSection`) permite elegir Push o Pull aunque no toque.
- La foto de perfil se muestra como avatar; los ajustes completos están en la pestaña Configuración.

### 2. Entrenamiento (`WorkoutView.swift`, se abre desde Sesión o Calendario)
- Lista los ejercicios de la rutina, cada uno con su nº de series de este entreno.
- Entrar en un ejercicio abre `ExerciseView`.
- Botón principal:
  - Entreno en curso → "Finalizar entrenamiento" (confirmación). Si no hay ninguna serie, el entreno se **descarta**.
  - Entreno ya finalizado (editado desde el calendario) → "Guardar y volver".
- Menú `…`: cancelar (en curso) o eliminar (ya finalizado) el entreno, con confirmación.

### 3. Ejercicio (`ExerciseView.swift`)
- Selector de **variante** si el ejercicio tiene (ver tabla de rutinas).
- Tarjeta **"Última vez"**: series de la última sesión anterior (mismo ejercicio y variante), agrupadas por peso, p. ej. `60 kg × 8, 8, 7`.
- Selector de **peso** (0–200 kg, paso 2,5, botones ± y slider) y **repeticiones** mediante `Stepper` (1–40), tanto al registrar como al editar una serie. Componente reutilizable `SetSliders`.
- Al abrir, precarga peso/reps de la última serie registrada (de la variante elegida al cambiar de variante).
- "Guardar serie N": inserta un `SetEntry` ligado al `Workout`.
- **Detección de récords**: si hay historial previo de ese ejercicio+variante y `weight > 0`, comprueba nuevo peso máximo y/o nuevo 1RM estimado; si hay récord muestra un banner 🏆 durante 3,5 s y háptico.
- **PR manual**: tarjeta discreta por ejercicio/variante para guardar como marca personal el peso y repeticiones actuales. Se conserva en `@AppStorage` (`manualPRData`).
- **Cronómetro de descanso**: al guardar una serie (y solo en ese evento) programa una única notificación local del sistema en el instante configurado (duración menos antelación). No muestra temporizador ni aviso dentro de la interfaz. El banner y sonido del sistema también se solicitan cuando la app está en primer plano.
- Lista de series del entreno con editar (hoja `EditSetView`) y borrar.
- Si el entreno es de un día pasado, las series nuevas se fechan en ese día (`workout.date + 60 s × nº de series`).

### 4. Calendario (`CalendarView.swift`, struct `CalendarTabView`)
- **Racha semanal**: una semana (lunes–domingo) cuenta como cumplida con **4 días entrenados**. La semana en curso no rompe la racha mientras no se complete. Muestra racha actual, mejor racha y 4 puntos con el progreso de la semana.
- **Resumen del mes**: entrenos, faltas y % de asistencia (entrenos / (entrenos + faltas)).
- **Cuadrícula mensual** con navegación de mes. Estados de cada día (`DayStatus`):
  - `trained`: círculo relleno con el color de acento.
  - `missed`: tocaba rutina, ya pasó y no hay series (círculo rojo con ✕). Solo cuenta desde `firstDay`.
  - `today`: hoy toca entrenar y aún no se ha hecho (borde de acento).
  - `scheduled`: día futuro con rutina prevista.
  - `rest`: sin rutina (o día pasado anterior a `firstDay`).
- **Detalle del día seleccionado**: tarjeta de entreno completado (series, volumen, series por ejercicio, botones Editar/Eliminar), de falta, de hoy, de previsto o de descanso.
- **Estancamiento**: si está habilitado, muestra una tarjeta de aviso cuando un ejercicio tiene al menos tres sesiones y no supera su mejor peso durante el periodo configurado (por defecto 28 días), siempre que siga habiendo actividad reciente. Es una señal orientativa, no un diagnóstico.
- **Registrar entreno a mano** en días pasados/hoy/descanso: elige Push o Pull y se crea un `Workout` con `finished = true` y se abre `WorkoutView` para añadir series.
- Al aparecer el calendario se borran los `Workout` con `finished == true` y sin series (los creados a mano que se abandonaron).

### 5. Progreso (`ProgressTabView.swift`)
- **Progreso global**: tarjetas de sesiones, series totales y volumen total (en toneladas); selector Fuerza / Volumen:
  - *Fuerza*: índice medio de 1RM estimado por ejercicio+variante respecto a su primera sesión (100 = inicio). Solo series con peso > 0.
  - *Volumen*: barras con el volumen (kg × reps) de cada día.
- **Récords personales**: por ejercicio y variante, mejor serie (mayor peso, desempate por reps), 1RM estimado y fecha. Ejercicios sin peso (peso 0) muestran el máximo de reps.
- **Por ejercicio**: selector de ejercicio, de variante ("Todas" por defecto) y de métrica (Peso máx., 1RM, Volumen, Reps máx. por sesión), gráfica de línea y tarjetas Último / Mejor / Cambio.
- "Sesión" en estas estadísticas = día natural con al menos una serie.

### 6. Configuración (`SettingsView.swift`, pestaña propia)
- Perfil: foto de perfil (PhotosPicker, recortada a cuadrado de 512 px y guardada como JPEG en `@AppStorage`) y nombre.
- Apariencia: tema oscuro, claro o del sistema y color de acento (azul, naranja, rojo, morado).
- Cronómetro: activar/desactivar; duración y antelación mediante sliders desplegables con edición manual numérica. La duración admite 1–120 minutos; el slider ofrece 1–30 minutos. La antelación tiene slider de hasta 120 segundos y permite introducir manualmente valores mayores, sin superar la duración. Las notificaciones locales requieren permiso del sistema y se presentan como banner/sonido incluso con la app abierta (según los ajustes de notificaciones, modos de concentración y resumen programado de iOS).
- Estancamiento: activar/desactivar y periodo configurable entre 14 y 90 días.
- Sección preparada para futuras opciones.

---

## Rutinas (fijas en código, `Routine.swift`)

No se guardan en la base de datos; viven en el enum `RoutineKind` (`push`, `pull`).

| Rutina | Título | Días | Ejercicios (variantes) |
|---|---|---|---|
| `push` | Pecho y tríceps | Lunes y jueves | Press inclinado (Smith / Peso libre), Extensión de tríceps en polea, Elevación lateral (Polea / Mancuernas), Fondos, Press plano guiado, Extensiones katana de tríceps |
| `pull` | Espalda y bíceps | Martes y viernes | Jalón al pecho (Jalón / Dominadas), Curl martillo, Remo en T (Polea / Máquina), Curl en polea, Pullover, Curl banco Scott |

- Miércoles, sábado y domingo = descanso (`RoutineKind.forDate` devuelve `nil`).
- `ExerciseDef` (`name`, `variants`) es un struct, no un modelo de SwiftData.

---

## Modelo de datos (`Models.swift`)

```
Workout (@Model)
  date: Date
  routineRaw: String        // rawValue de RoutineKind ("push" | "pull")
  finished: Bool            // false = entreno en curso
  sets: [SetEntry]          // deleteRule: .cascade, inverse: \SetEntry.workout
  routine: RoutineKind      // computada; fallback a .push

SetEntry (@Model)
  exercise: String          // nombre del ejercicio (texto, NO relación)
  variant: String           // "" si el ejercicio no tiene variantes
  weight: Double
  reps: Int
  timestamp: Date           // base de TODAS las estadísticas y del historial
  workout: Workout?
```

`modelContainer(for: [Workout.self, SetEntry.self])` se declara en `GymStatsApp`.

**Ajustes en `UserDefaults` / `@AppStorage`:**

| Clave | Tipo | Uso |
|---|---|---|
| `accentChoice` | String | color de acento (`AccentChoice.rawValue`) |
| `userName` | String | nombre mostrado en Sesión |
| `profilePhoto` | Data | foto de perfil (JPEG) |
| `startDate` | Double (timeIntervalSince1970) | fecha desde la que se cuentan faltas; se fija en el primer arranque (`GymStatsApp.init`) |
| `appAppearance` | String | tema (`dark`, `light`, `system`) |
| `restTimerEnabled` | Bool | activa el cronómetro automático |
| `restDuration` | Int | duración del descanso en segundos |
| `restNoticeLead` | Int | antelación del único aviso en segundos |
| `restTimerEnd` | Double | fin del temporizador activo |
| `restTimerNoticeSent` | Bool | evita avisos duplicados |
| `stagnationEnabled` | Bool | activa la detección de estancamiento |
| `stagnationDays` | Int | periodo de detección en días |
| `manualPRData` | Data (JSON Codable) | PR manual por ejercicio y variante |

---

## Estructura del proyecto

```
project.yml                  # config XcodeGen (sources: GymStats/)
GymStats/
  GymStatsApp.swift          # @main, ModelContainer, tint, locale, RootView (TabView)
  Models.swift               # Workout, SetEntry
  Routine.swift              # ExerciseDef, RoutineKind (rutinas y calendario semanal)
  Theme.swift                # AccentChoice, appAccent (Environment), Theme, .card(),
                             # Calendar.es, esDate, formatWeight, estimated1RM,
                             # AvatarView, UIImage.squareThumbnail
  HomeView.swift             # pestaña Sesión
  WorkoutView.swift          # lista de ejercicios del entreno
  ExerciseView.swift         # registro de series + SetSliders + EditSetView
  CalendarView.swift         # pestaña Calendario (struct CalendarTabView)
  ProgressTabView.swift      # pestaña Progreso
  SettingsView.swift         # pestaña Configuración y preferencias
  RestTimer.swift            # temporizador y notificación local del sistema
  Assets.xcassets/           # AppIcon (icon.png 1024×1024, mancuerna negra sobre fondo oscuro)
.gitignore
```

> Nota: `Info.plist` se genera con XcodeGen a partir de `project.yml`. Para regenerar el proyecto: `xcodegen generate`.

---

## Convenciones y decisiones de diseño

- **Estilo visual**: fondo degradado oscuro (`Theme.background`), tarjetas con `.card()` (`Theme.card`, esquinas de 18 pt `.continuous`), color de acento vía `@Environment(\.appAccent)`. Usar siempre estos helpers en vez de colores sueltos.
- **Fechas**: usar `Calendar.es` y `esDate(_:_:)`. No usar `Calendar.current` ni `.formatted` sin locale español.
- **Peso**: formatear con `formatWeight` (sin decimales si es entero, 1 decimal si no).
- **1RM estimado**: fórmula de Epley, `peso × (1 + reps / 30)`. Existe `estimated1RM(_:_:)` en `Theme.swift`, pero la fórmula también está escrita a mano en `ProgressTabView`.
- **Textos de UI** en español, tono cercano (tuteo).
- **Confirmaciones**: toda acción destructiva (eliminar/cancelar entreno) usa `confirmationDialog`.
- **Háptica**: `.sensoryFeedback` en guardar, borrar, récord y selección.
- **Swift 5 language mode** (`SWIFT_VERSION: "5.0"`), sin dependencias de terceros.
- Los ejercicios se identifican por **nombre** (String), no por ID.

---

## Cosas a tener en cuenta (deuda técnica conocida)

1. Renombrar un ejercicio en `Routine.swift` **desvincula su historial** (las series guardan el nombre como texto). Si hace falta renombrar, hay que migrar los `SetEntry`.
2. La tarjeta de falta (`missedCard` en `CalendarView`) siempre dice "Hoy faltaste al gym", aunque se mire un día pasado.
3. `RoutineKind.forDate` usa `Calendar.current` mientras el resto de la app usa `Calendar.es`.
4. La fórmula del 1RM está duplicada (`estimated1RM` y expresiones inline en `ProgressTabView`).
5. Las rutinas y días de la semana son fijos en código: no hay forma de editarlos desde la app.
6. Sin exportación/copia de seguridad de datos.
7. `startDate` se fija al primer arranque: los días anteriores no cuentan como falta.

---

## Cómo trabajar con Claude en este proyecto

1. Al empezar un chat nuevo, pasar este README + los `.swift` relevantes (o el proyecto entero en zip con código fuente; **no** un `.ipa`, Claude no puede leer código compilado).
2. Cada vez que Claude haga un cambio: actualizar las secciones afectadas de este README y añadir una entrada al registro de cambios (fecha, qué, archivos tocados).
3. Entregar archivos completos modificados, no fragmentos, salvo cambios minúsculos.
4. Mantener las convenciones de arriba (tema, fechas, textos en español).

---

## Registro de cambios

| Fecha | Cambio | Archivos |
|---|---|---|
| 2026-11-12 | Creación del README con el contexto inicial de la app (v1.0). | `README.md` |
| 2026-11-12 | Nueva pestaña Configuración, apariencia configurable, cronómetro por guardado de serie con aviso único, PR manual, detector de estancamiento y variantes de Remo en T. | `GymStatsApp.swift`, `HomeView.swift`, `SettingsView.swift`, `Theme.swift`, `RestTimer.swift`, `ExerciseView.swift`, `CalendarView.swift`, `Routine.swift`, `README.md` |
| 2026-11-12 | Ampliado el selector de repeticiones de 2–14 a 2–40, también al editar series. Corregidas dos descripciones obsoletas de apariencia y acceso a Configuración. | `ExerciseView.swift`, `README.md` |
| 2026-11-12 | Eliminado el temporizador/aviso dentro de la app; el aviso pasa a ser una notificación del sistema también en primer plano. Ajustes de descanso con sliders desplegables y edición manual; repeticiones con Stepper 1–40. | `RestTimer.swift`, `SettingsView.swift`, `ExerciseView.swift`, `GymStatsApp.swift`, `README.md` |
