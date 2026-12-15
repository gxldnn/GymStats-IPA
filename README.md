# GymStats

Aplicacion para iOS, escrita en Swift y SwiftUI, para registrar entrenamientos de gimnasio, llevar el progreso a lo largo del tiempo y mantener una copia de seguridad de los datos sin depender de ningun servidor.

## Tabla de contenidos

1. Vision general
2. Funciones principales
   - Sesion de entrenamiento
   - Calendario
   - Progreso
   - Rutinas personalizables
   - Copia de seguridad
   - Configuracion
3. Modelo de datos
4. Arquitectura del proyecto
5. Requisitos e instalacion
6. Notas de migracion

## 1. Vision general

GymStats organiza el trabajo del gimnasio en rutinas compuestas por ejercicios. Cada ejercicio puede tener variantes (por ejemplo, distintas maquinas o agarres). El usuario registra series con peso y repeticiones, la app calcula volumen, 1RM estimado y records personales, y presenta la evolucion en graficas por ejercicio y de forma global.

La app funciona completamente en local mediante SwiftData. No requiere cuenta, ni conexion a internet, ni ningun backend propio. La persistencia de los datos frente a perdida del dispositivo o reinstalacion se resuelve con un sistema de copia de seguridad manual y automatica hacia una carpeta elegida por el usuario (por ejemplo, iCloud Drive).

## 2. Funciones principales

### Sesion de entrenamiento

- Pantalla de inicio que muestra la rutina o rutinas programadas para el dia segun el calendario configurado.
- Si hay un entrenamiento en curso, permite continuarlo en lugar de empezar uno nuevo.
- Si ya se completo el entrenamiento del dia, lo indica y ofrece la opcion de registrar un entrenamiento adicional de forma manual.
- Dentro de un entrenamiento, cada ejercicio muestra cuantas series lleva registradas y permite entrar a registrar nuevas. Si el ejercicio tiene un numero de series objetivo configurado, se muestra como contador de progreso (por ejemplo, 2/4) en lugar del simple recuento.
- Por cada ejercicio:
  - Selector de variante (si el ejercicio tiene mas de una).
  - Resumen de la ultima sesion registrada para esa variante.
  - Controles de peso y repeticiones mediante deslizadores y botones de paso rapido.
  - En ejercicios marcados como "lastre" (por ejemplo, dominadas o fondos), el deslizador registra el peso añadido (un disco, un cinturon lastrado) en lugar del peso total; la app suma automaticamente el peso corporal definido en el perfil para calcular y guardar el peso total de la serie.
  - Deteccion automatica de record personal (por peso maximo y por 1RM estimado), con aviso visual y vibracion.
  - Marcado manual de record por variante, independiente del calculo automatico.
  - Edicion y borrado de series ya registradas dentro de la sesion.
- Temporizador de descanso configurable que se activa al guardar una serie y notifica mediante notificacion local del sistema, incluso con la app en segundo plano.
- Finalizar el entrenamiento solicita confirmacion y descarta automaticamente los entrenamientos que quedan sin ninguna serie registrada.

### Calendario

- Vista mensual con indicador visual por dia: entrenado, falta, pendiente para hoy, programado a futuro o descanso.
- Las faltas solo se contabilizan a partir de la fecha de instalacion de la app o de la fecha en que empezo a usarse.
- Racha de semanas cumplidas, calculada segun el numero de dias que la rutina tenga programados esa semana (y no un numero fijo).
- Indicador de progreso de la semana en curso.
- Resumen del mes: entrenamientos realizados, faltas y porcentaje de asistencia.
- Detalle del dia seleccionado:
  - Si hubo entrenamiento, lista de ejercicios realizados con numero de series y volumen total, con acceso directo a editar las series o eliminar el entrenamiento de ese dia.
  - Si fue una falta, aviso y opcion de registrar el entrenamiento de ese dia de forma retroactiva.
  - Si fue un dia de descanso, opcion de registrar igualmente un entrenamiento manual.
- Aviso de posible estancamiento: identifica ejercicios con series recientes que llevan un numero configurable de dias sin superar su mejor marca de peso, tras un minimo de sesiones registradas.

### Progreso

- Selector de periodo (1 mes, 3 meses, 6 meses, 1 año, historial completo), persistente entre sesiones.
- Progreso global:
  - Numero de sesiones, numero de series y volumen total del periodo.
  - Grafica de indice de fuerza: evolucion del 1RM estimado medio respecto a la primera sesion de cada ejercicio (base 100).
  - Grafica de volumen total por sesion.
- Progreso por ejercicio:
  - Seleccion rapida de ejercicio mediante chips deslizables.
  - Filtro por variante.
  - Cuatro metricas seleccionables: peso maximo, 1RM estimado, volumen y repeticiones maximas, todas por sesion.
  - Grafica interactiva: tocar o arrastrar muestra el valor exacto de cada sesion; marca la mejor marca del periodo.
  - Resumen de ultimo valor, mejor valor y variacion respecto al primer registro del periodo.
- Listado de records personales por ejercicio y variante, con fecha, y acceso directo a su grafica de evolucion.

### Rutinas personalizables

- Las rutinas ya no son fijas en el codigo: se crean, renombran, reordenan y archivan desde la propia app.
- Cada rutina define los dias de la semana en que esta programada. Un cambio de dias se aplica desde la fecha en que se hace, sin alterar el historial de faltas ya registrado.
- Dentro de una rutina se pueden añadir, reordenar y quitar ejercicios, y editar sus variantes y la variante predeterminada.
- Un ejercicio o una rutina con historial registrado no se borra al quitarse: se archiva, y su progreso sigue disponible en la seccion de Progreso. Puede recuperarse en cualquier momento.
- Renombrar un ejercicio o una variante actualiza de forma coherente todas las series, records y rutinas que lo referencian, evitando que el historial se divida por un simple cambio de nombre o una errata.
- Cada ejercicio (o cada variante, si tiene varias) puede marcarse como "lastre" desde su pantalla de edicion, y puede definirse o quitarse su numero de series objetivo.
- Al añadir un ejercicio nuevo, la app sugiere los ejercicios ya existentes para evitar duplicados por diferencias de mayusculas, acentos o espacios.
- Un entrenamiento ya iniciado conserva la lista de ejercicios que tenia al empezar; si la rutina se edita mientras ese entrenamiento esta en curso, se pregunta si los cambios deben aplicarse tambien a el.
- Cada ejercicio puede tener un numero de series objetivo, editable desde su pantalla de edicion. Si se define, durante el entrenamiento se muestra un contador de progreso (por ejemplo, 2/4) tanto en la lista de ejercicios como en la pantalla de registro; si no se define, no se muestra ningun contador.
- La primera vez que se instala la app se crean automaticamente cuatro rutinas de ejemplo (Empuje, Tiron, Torso y Brazo-hombro-antebrazo, programadas de lunes a viernes), ya con sus series objetivo configuradas. Pueden editarse o borrarse libremente como cualquier otra rutina.

### Copia de seguridad

- Copia automatica: al finalizar cada entrenamiento, la app guarda una copia en una carpeta elegida por el usuario (por ejemplo, una carpeta en iCloud Drive). Se conservan las ultimas copias y, adicionalmente, la mas completa, para no perder datos aunque una copia reciente este vacia por algun fallo.
- Copia manual mediante tres formatos:
  - Archivo JSON, que conserva la estructura completa (entrenamientos, series, records manuales y rutinas) y permite una restauracion integra.
  - Texto comprimido y codificado, pensado para pegar en una nota o un correo sin necesidad de gestionar archivos.
  - Archivo CSV, pensado para abrir en Excel o similar; no se puede usar para restaurar.
- Restauracion desde carpeta automatica, archivo o texto pegado, con dos modos:
  - Combinar: añade lo que falte sin tocar lo que ya existe en el dispositivo.
  - Reemplazar: deja los datos exactamente como estan en la copia elegida.
  - Antes de restaurar se muestra un resumen de la copia (fecha, numero de entrenamientos, series y rutinas) y, si hay datos actuales, una comparacion con lo que se tiene en el dispositivo.
- Deshacer restauracion: se guarda automaticamente un respaldo de seguridad justo antes de restaurar, por si se desea revertir la operacion.
- Indicador en la pantalla de inicio que avisa quietamente cuando no hay copia de seguridad, cuando la ultima copia automatica fallo o cuando la instalacion de la aplicacion esta a punto de caducar (relevante para instalaciones fuera de la App Store).
- La foto de perfil del usuario queda excluida de todas las copias de seguridad por motivos de tamaño.

### Configuracion

- Nombre y foto de perfil del usuario.
- Perfil corporal: peso, altura y sexo, usados para calcular el peso total en ejercicios con lastre.
- Tema de apariencia (oscuro, claro o segun el sistema) y color de acento.
- Configuracion del temporizador de descanso: activacion, duracion y aviso con antelacion antes de que termine.
- Configuracion de la deteccion de estancamiento: activacion y numero de dias sin mejora que la dispara.
- Acceso a la pantalla de gestion de rutinas.
- Acceso a la pantalla de copia de seguridad.

## 3. Modelo de datos

Persistencia mediante SwiftData, con los siguientes modelos principales:

- `Workout`: un entrenamiento, con fecha, rutina asociada, lista de ejercicios tal como estaba definida la rutina en el momento de crearse, y estado de finalizado.
- `SetEntry`: una serie individual (ejercicio, variante, peso, repeticiones y marca de tiempo), asociada a un entrenamiento.
- `ManualRecord`: un record personal marcado manualmente por el usuario, por ejercicio y variante.
- `RoutineTemplate`: una rutina editable, con nombre, posicion, estado de archivado e historial de dias programados.
- `ExerciseTemplate`: un ejercicio dentro de una rutina, con sus variantes, variante predeterminada, posicion y estado de archivado.

Todos los registros llevan un identificador estable que se usa tanto para las relaciones internas como para la comparacion y combinacion de datos al restaurar una copia de seguridad.

## 4. Arquitectura del proyecto

El proyecto esta organizado en los siguientes archivos Swift:

| Archivo | Responsabilidad |
|---|---|
| `GymStatsApp.swift` | Punto de entrada de la aplicacion, configuracion del contenedor de datos y preparacion inicial. |
| `Models.swift` | Modelos de datos persistentes y migracion de versiones anteriores. |
| `Routine.swift` | Definicion de ejercicio y de las rutinas originales, usadas como referencia para la migracion. |
| `RoutineLibrary.swift` | Logica de negocio sobre rutinas: calendario de dias, catalogo de ejercicios, alta, baja, renombrado y preparacion de datos al arrancar. |
| `RoutineEditorView.swift` | Pantallas para crear, editar y reordenar rutinas y ejercicios. |
| `HomeView.swift` | Pantalla de inicio con la sesion del dia. |
| `CalendarView.swift` | Pantalla de calendario, rachas y deteccion de estancamiento. |
| `ExerciseView.swift` | Pantalla de registro de series de un ejercicio y edicion de series existentes. |
| `ProgressTabView.swift` | Pantalla de progreso, graficas y listado de records personales. |
| `WorkoutView.swift` | Pantalla de un entrenamiento en curso o finalizado. |
| `BackupFormat.swift` | Formato de la copia de seguridad, codificacion, validacion y nombres de archivo. |
| `BackupManager.swift` | Gestion de la carpeta de copia automatica, exportacion, importacion y restauracion. |
| `BackupView.swift` | Pantalla de copia de seguridad y aviso en la pantalla de inicio. |
| `SettingsView.swift` | Pantalla de configuracion. |
| `Theme.swift` | Utilidades compartidas: tema visual, formato de fecha y numeros, calendario localizado. |
| `RestTimer.swift` | Temporizador de descanso y notificaciones locales. |

## 5. Requisitos e instalacion

- Xcode con soporte para Swift y SwiftData.
- Despliegue en un dispositivo o simulador con iOS compatible con SwiftData.

Pasos:

1. Añadir todos los archivos `.swift` del proyecto al target de la aplicacion.
2. Compilar e instalar sobre el dispositivo, preferiblemente sin desinstalar una version anterior si se quiere conservar el historial existente.
3. Abrir la aplicacion: la primera vez se completan automaticamente los datos de versiones anteriores y se crean las rutinas iniciales si no existe ninguna.
4. Desde Configuracion, elegir una carpeta para la copia de seguridad automatica.

## 6. Notas de migracion

Esta version incorpora cambios en el modelo de datos respecto a versiones anteriores (identificadores estables en entrenamientos y series, y rutinas como entidades editables en lugar de estar fijas en el codigo). La migracion se ejecuta una unica vez al abrir la aplicacion tras actualizar, es segura de repetir y no requiere ninguna accion por parte del usuario. Los datos existentes, incluidos los records marcados manualmente, se conservan integros.

Si la instalacion ya tenia al menos una rutina creada (incluida la rutina fija, no editable, de versiones muy antiguas), las nuevas rutinas de ejemplo no se añaden automaticamente para no interferir con lo que el usuario ya tenga configurado; pueden crearse manualmente desde la pantalla de gestion de rutinas. El historial de series de ejercicios anteriores no se fusiona automaticamente con los ejercicios de las rutinas nuevas si no comparten exactamente el mismo nombre; renombrar un ejercicio desde la pantalla de edicion (Configuracion → Rutinas) para que coincida con el nuevo nombre une el historial de ambos de forma automatica.
