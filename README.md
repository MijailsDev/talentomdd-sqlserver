# TalentoMDD: base de datos e interfaz

Proyecto grupal de Base de Datos (2.ª unidad). TalentoMDD es un portal de empleabilidad que conecta a estudiantes
y egresados de la UNAMAD con empresas verificadas. Este repositorio tiene las dos partes del proyecto:

| Parte | Carpeta | Tecnología |
|---|---|---|
| **1. Base de datos** | [`sql/`](sql) | SQL Server (T-SQL) |
| **2. Interfaz** | [`interfaz/`](interfaz) | C# con ASP.NET Core, HTML, CSS y JavaScript |

![Un egresado postula a una oferta y el panel muestra el COMMIT y las filas guardadas](docs/capturas/estudiante.png)

## Cómo ejecutar el proyecto

Requisitos: Windows, SQL Server 2019 o superior con `sqlcmd`, y el [SDK de .NET 9](https://dotnet.microsoft.com/download/dotnet/9.0).
La primera vez hace falta internet para descargar un paquete de .NET.

Desde la carpeta del repositorio, en PowerShell:

**1. Crear la base de datos con los datos de prueba**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\ejecutar.ps1 -SinPruebas
```

**2. Abrir la interfaz**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\interfaz.ps1
```

Se abre en `http://localhost:5080`. Para entrar, basta un clic en una de las **cuentas de prueba** de la pantalla de inicio.

> El primer comando borra la base `TalentoMDD` si ya existe y la crea de nuevo en `localhost`, con autenticación de Windows.
> Para otro servidor, agrega `-Servidor "MI-PC\SQLEXPRESS"` al primer comando y cambia `Servidor` en `interfaz/appsettings.json`.

## Parte 1: base de datos

- **3 esquemas:** `Academico` (personas y carreras), `Bolsa` (empresas, ofertas y postulaciones) y `Auditoria` (rastro inmutable). 18 tablas con claves foráneas que cruzan los esquemas.
- **5 roles:** estudiante, docente, empresa, admin y auditor, con 14 grupos de `DENY` sobre información sensible. Un rol técnico, `rol_acceso`, solo sirve para iniciar sesión.
- **3 operaciones ACID:** postular, cambiar el estado de una postulación y verificar una empresa, con `TRY…CATCH`, `ROLLBACK` y bloqueos para la concurrencia.
- **9 triggers:** 3 `AFTER` de historial y 6 `INSTEAD OF` para bajas lógicas e inmutabilidad de la auditoría.
- **7 consultas analíticas:** con CTE (una recursiva) y funciones de ventana.

| Fase del taller | Documento | Scripts |
|---|---|---|
| 1. Esquemas y gobernanza | [Esquemas, roles y DENY](docs/fase-1-esquemas-y-gobernanza.md) | `01_esquemas`, `02_tablas`, `03_seguridad_roles` |
| 2. Reglas de negocio y ACID | [Matriz de reglas de negocio](docs/fase-2-matriz-reglas-de-negocio.md) | `04_triggers_auditoria`, `05_procedimientos_acid` |
| 3. Modelo entidad-relación | [Modelo lógico](docs/fase-3-modelo-logico.md) | `06_datos_prueba`, `07_consultas_analiticas` |
| 4. Auditoría cruzada | [Ficha de revisión](informe/Fase4-Ficha-Revision.pdf) | Se hace en clase con otro grupo |

Además:

- **Pruebas:** `08_pruebas.sql` comprueba 56 casos de reglas, permisos, triggers e inicio de sesión.
- **Explicación paso a paso:** [Presentacion_TalentoMDD.sql](presentacion/Presentacion_TalentoMDD.sql), para abrir en SSMS.
- **Diagramas interactivos:** [docs/diagramas.html](docs/diagramas.html), para abrir en el navegador.
- **Informe:** [Documentacion-TalentoMDD.pdf](informe/Documentacion-TalentoMDD.pdf).
- **Decisiones de diseño:** [por qué el modelo es como es](docs/decisiones-de-diseno.md).

### Ejecutar las pruebas

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\ejecutar.ps1
```

Crea la base desde cero y muestra una tabla con `OK` o `FALLA` en cada caso. Las pruebas modifican los datos:
para volver a los iniciales, repite el comando con `-SinPruebas`.

Los scripts también se pueden ejecutar uno por uno en SSMS, en orden. Con `sqlcmd` a mano, usa `-I`
(`QUOTED_IDENTIFIER ON`, necesario para los índices filtrados) y `-f 65001` (UTF-8).

## Parte 2: interfaz

Cada persona inicia sesión y ve solo las pantallas de su rol. A la derecha, el panel **En la base de datos** enseña
el procedimiento que se ejecutó, si terminó en `COMMIT` o `ROLLBACK` y qué filas se guardaron.

| Cuenta | Qué puede hacer |
|---|---|
| Estudiante o egresado | Ver ofertas, postular y seguir sus postulaciones |
| Docente | Ver ofertas y el directorio. Si intenta postular, la base lo impide |
| Empresa | Mover a sus postulantes entre etapas, aceptar o rechazar |
| Administrador | Verificar empresas, ver los reportes y los permisos |
| Auditor | Leer la auditoría y comprobar que no se puede borrar |

**Pantalla de entrada**

![Pantalla de entrada con correo, contraseña y cuentas de prueba](docs/capturas/entrada.png)

**Empresa:** la base rechaza aceptar a alguien que no pasó por una entrevista

![Tablero de postulantes con un ROLLBACK en el panel](docs/capturas/empresa.png)

**Reportes:** consultas con CTE y funciones de ventana

![Reportes con gráficos de barras](docs/capturas/reportes.png)

### Inicio de sesión

- La contraseña se comprueba dentro de SQL Server (`Academico.usp_IniciarSesion`). La base guarda una sal y un hash SHA-256, nunca la contraseña.
- Tras 5 intentos fallidos en 5 minutos, ese correo queda bloqueado. Cada fallo se anota en `Auditoria.ErrorTransaccion`.
- El servidor toma la identidad de la sesión, así que nadie puede actuar en nombre de otra persona cambiando la petición.
- La pantalla de entrada muestra **cuentas de prueba**, todas ficticias. Están en `interfaz/appsettings.json`; si se borra `CuentasDePrueba`, dejan de mostrarse.

Es una demostración. Para usarla en internet harían falta HTTPS, un hash lento (como Argon2) y quitar el botón **Restaurar datos**, que borra y vuelve a crear la base sin pedir sesión.

## Carpetas

```
sql/          base de datos: scripts T-SQL numerados en orden de ejecución
interfaz/     interfaz web
  Program.cs    rutas, sesión y control por rol
  Base.cs       conexión con SQL Server
  wwwroot/      páginas, estilos y JavaScript
scripts/      comandos para crear la base y abrir la interfaz
docs/         documentos de cada fase, diagramas y capturas
informe/      informe del taller y ficha de la Fase 4
presentacion/ SQL comentado para exponer el proyecto
```
