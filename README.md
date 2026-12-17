# TalentoMDD · Base de datos en SQL Server

Proyecto grupal de Base de Datos (2.ª unidad): diseño en **SQL Server** de la base de datos de TalentoMDD,
un portal de empleabilidad que conecta a estudiantes y egresados de la UNAMAD con empresas verificadas.

Sigue las fases del **Taller Práctico: Arquitectura y Reglas de Negocio** del curso.

## Contenido

| Fase del taller | Documento | Scripts |
|---|---|---|
| 1 · Esquemas y gobernanza | [docs/fase-1-esquemas-y-gobernanza.md](docs/fase-1-esquemas-y-gobernanza.md) | `sql/01_esquemas.sql`, `sql/02_tablas.sql`, `sql/03_seguridad_roles.sql` |
| 2 · Reglas de negocio y ACID | [docs/fase-2-matriz-reglas-de-negocio.md](docs/fase-2-matriz-reglas-de-negocio.md) | `sql/04_triggers_auditoria.sql`, `sql/05_procedimientos_acid.sql` |
| 3 · Modelo entidad-relación core | [docs/fase-3-modelo-logico.md](docs/fase-3-modelo-logico.md) | `sql/06_datos_prueba.sql`, `sql/07_consultas_analiticas.sql` |
| Pruebas | — | `sql/08_pruebas.sql` (51 pruebas) |
| Presentación | Guía comentada, paso a paso: [presentacion/Presentacion_TalentoMDD.sql](presentacion/Presentacion_TalentoMDD.sql) | `sql/09_descripciones.sql` (explicaciones guardadas en la base) |
| Interfaz web | [Cómo abrirla](#interfaz-web) | `interfaz/` (C#), `sql/10_procedimientos_consulta.sql` |
| 4 · Auditoría cruzada | Se hace en clase con otro grupo | — |

**Diagramas interactivos:** abre [docs/diagramas.html](docs/diagramas.html) en el navegador. Tiene el mapa de accesos por rol (Fase 1), el simulador de transacciones con COMMIT/ROLLBACK (Fase 2) y el modelo ER con las consultas analíticas (Fase 3). Los documentos de cada fase también traen diagramas Mermaid con estilo.

Por qué el modelo es como es: [docs/decisiones-de-diseno.md](docs/decisiones-de-diseno.md).

## Resumen

- **3 esquemas:** `Academico` (personas y carreras), `Bolsa` (empresas, ofertas y postulaciones) y `Auditoria` (rastro inmutable). 18 tablas con claves foráneas que cruzan los esquemas.
- **5 roles:** estudiante, docente, empresa, admin y auditor, con 14 grupos de `DENY` sobre información sensible.
- **3 operaciones ACID:** postular, cambiar el estado de una postulación y verificar una empresa, con `TRY…CATCH`, `ROLLBACK` y bloqueos para la concurrencia.
- **9 triggers:** 3 `AFTER` de historial y 6 `INSTEAD OF` para bajas lógicas e inmutabilidad de la auditoría.
- **7 consultas analíticas:** con CTE (una recursiva) y funciones de ventana.

## Cómo ejecutarlo

Requisitos: SQL Server 2019 o superior y `sqlcmd`. Desde la raíz del repositorio, en PowerShell:

```powershell
.\scripts\ejecutar.ps1
```

El script borra y vuelve a crear la base `TalentoMDD` en `localhost` (autenticación de Windows) y
ejecuta los archivos de `sql/` en orden. Para otro servidor: `.\scripts\ejecutar.ps1 -Servidor "MI-PC\SQLEXPRESS"`.

También se pueden abrir los archivos en SSMS o Azure Data Studio y ejecutarlos uno por uno, en orden.
Con `sqlcmd` a mano, usa `-I` (`QUOTED_IDENTIFIER ON`, necesario para los índices filtrados) y `-f 65001` (UTF-8).

`08_pruebas.sql` termina con una tabla de resultados (`OK` / `FALLA`) y modifica los datos de prueba:
vuelve a correr `ejecutar.ps1` para empezar de cero. Con `-SinPruebas` se crea la base sin ejecutarlas.

## Interfaz web

Muestra el funcionamiento de la base: se entra como estudiante, docente, empresa, administrador o auditor,
y cada operación enseña el procedimiento ejecutado, si terminó en `COMMIT` o `ROLLBACK` y las filas que se guardaron.

Requisitos: la base creada con `ejecutar.ps1` y el SDK de .NET 9. Luego:

```powershell
.\scripts\interfaz.ps1
```

Se abre en `http://localhost:5080` y solo funciona en la misma computadora. Usa la sesión de Windows, así que no hay contraseñas.
Para otro servidor, cambia `Servidor` en `interfaz/appsettings.json`. Es una demostración: la persona se elige de una lista, sin inicio de sesión.

## Estructura

```
docs/         documentos de cada fase (matrices, mapas y diagramas en Mermaid)
sql/          scripts T-SQL numerados en el orden de ejecución
presentacion/ SQL comentado para exponer el proyecto
informe/      informe del taller y ficha de revisión de la Fase 4
interfaz/     interfaz web en C# (ASP.NET Core)
scripts/      ejecutar.ps1: crea la base completa y corre las pruebas; interfaz.ps1: abre la interfaz
```
