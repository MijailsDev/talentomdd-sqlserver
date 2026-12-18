# Fase 3 · Esbozo del modelo entidad-relación core

**Scripts:** `sql/02_tablas.sql` (definición), `sql/06_datos_prueba.sql` (datos), `sql/07_consultas_analiticas.sql` (consultas)

## 1. Las 7 tablas centrales (cross-schema)

Estas 7 tablas conectan los tres esquemas y sostienen las tres operaciones críticas de la Fase 2:

| Tabla | Esquema | Papel |
|---|---|---|
| `Carrera` | Academico | Catálogo que segmenta estudiantes y ofertas |
| `Usuario` | Academico | Estudiantes, egresados, docentes, representantes de empresa y admins |
| `Empresa` | Bolsa | Entidad que publica. La verifica un admin |
| `Oferta` | Bolsa | Convocatoria de práctica, empleo o voluntariado |
| `OfertaCarrera` | Bolsa | Tabla puente N:M entre ofertas y carreras (**cruza a Academico**) |
| `Postulacion` | Bolsa | Relación N:M entre estudiantes y ofertas, con estado (**cruza a Academico**) |
| `PostulacionHistorial` | Auditoria | Línea de tiempo inmutable de cada postulación (**cruza a Bolsa**) |

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
erDiagram
    Academico_Carrera ||--o{ Academico_Usuario : "estudia"
    Academico_Carrera ||--o{ Bolsa_OfertaCarrera : "es destino de"
    Academico_Usuario |o--o| Bolsa_Empresa : "representa"
    Academico_Usuario ||--o{ Bolsa_Postulacion : "postula"
    Bolsa_Empresa ||--o{ Bolsa_Oferta : "publica"
    Bolsa_Oferta ||--|{ Bolsa_OfertaCarrera : "va dirigida a"
    Bolsa_Oferta ||--o{ Bolsa_Postulacion : "recibe"
    Bolsa_Postulacion ||--|{ Auditoria_PostulacionHistorial : "registra"

    Academico_Carrera {
        int CarreraId PK
        int FacultadId FK
        varchar Codigo UK
        nvarchar Nombre
    }
    Academico_Usuario {
        int UsuarioId PK
        varchar Rol "CHECK 6 valores"
        nvarchar Correo UK "CHECK @unamad.edu.pe"
        char CodigoEstudiante UK
        int CarreraId FK
        tinyint Ciclo "CHECK 1-12"
        nvarchar CvRuta "sensible"
        varbinary ClaveHash "sensible"
        bit Activo
    }
    Bolsa_Empresa {
        int EmpresaId PK
        int PropietarioId FK,UK "a Academico.Usuario"
        varchar Estado "pendiente, verificada, rechazada"
        char Ruc UK "sensible, CHECK 11 digitos"
        nvarchar RazonSocial
        int PracticantesHistoricos
    }
    Bolsa_Oferta {
        int OfertaId PK
        int EmpresaId FK
        varchar Tipo "pre, pro, emp, vol"
        tinyint CicloMinimo
        bit SoloEgresados
        int Vacantes "CHECK > 0"
        date FechaLimite
        bit Destacada
        bit Activa
    }
    Bolsa_OfertaCarrera {
        int OfertaId PK,FK
        int CarreraId PK,FK "a Academico.Carrera"
    }
    Bolsa_Postulacion {
        int PostulacionId PK
        int OfertaId FK,UK
        int EstudianteId FK,UK "a Academico.Usuario"
        varchar Estado "6 estados"
        datetime2 CreadoEn
    }
    Auditoria_PostulacionHistorial {
        bigint HistorialId PK
        int PostulacionId FK "a Bolsa.Postulacion"
        varchar EstadoAnterior
        varchar EstadoNuevo
        nvarchar Nota
        int UsuarioAppId
        sysname UsuarioBD
        datetime2 FechaHora
    }
```

## 2. Modelo completo (18 tablas)

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
erDiagram
    Academico_Facultad ||--o{ Academico_Carrera : ""
    Academico_Carrera ||--o{ Academico_Usuario : ""
    Academico_Usuario ||--o{ Academico_UsuarioHabilidad : ""
    Academico_Habilidad ||--o{ Academico_UsuarioHabilidad : ""
    Academico_Usuario ||--o{ Academico_Conexion : "sigue a"
    Academico_Usuario |o--o| Bolsa_Empresa : ""
    Bolsa_Empresa ||--o{ Bolsa_Oferta : ""
    Bolsa_Oferta ||--o{ Bolsa_OfertaCarrera : ""
    Academico_Carrera ||--o{ Bolsa_OfertaCarrera : ""
    Bolsa_Oferta ||--o{ Bolsa_OfertaHabilidad : ""
    Academico_Habilidad ||--o{ Bolsa_OfertaHabilidad : ""
    Bolsa_Oferta ||--o{ Bolsa_Postulacion : ""
    Academico_Usuario ||--o{ Bolsa_Postulacion : ""
    Bolsa_Oferta ||--o{ Bolsa_OfertaGuardada : ""
    Academico_Usuario ||--o{ Bolsa_OfertaGuardada : ""
    Academico_Usuario ||--o{ Bolsa_Notificacion : ""
    Bolsa_Postulacion ||--o{ Auditoria_PostulacionHistorial : ""
    Bolsa_Empresa ||--o{ Auditoria_EmpresaHistorial : ""
    Academico_Usuario ||--o{ Auditoria_UsuarioRolHistorial : ""
```

`Bolsa.Noticia` y `Auditoria.ErrorTransaccion` no tienen relaciones.

En la [página interactiva de diagramas](diagramas.html#fase-3) puedes tocar cada tabla para ver sus relaciones y qué consultas analíticas la usan.

## 3. Normalización

| Forma normal | Cómo se cumple |
|---|---|
| **1FN** (valores atómicos) | Las listas que se usan para filtrar o cruzar están en tablas puente: las carreras de una oferta en `Bolsa.OfertaCarrera`, sus habilidades en `Bolsa.OfertaHabilidad` y las del usuario en `Academico.UsuarioHabilidad`. |
| **2FN** (sin dependencias parciales) | Las tablas con clave compuesta (`OfertaCarrera`, `OfertaHabilidad`, `UsuarioHabilidad`, `OfertaGuardada`, `Conexion`) solo guardan la clave, más la fecha en las dos últimas. Ningún atributo depende de una parte de la clave. |
| **3FN** (sin dependencias transitivas) | El nombre de la carrera vive solo en `Carrera` y el de la empresa solo en `Empresa`. La oferta guarda `EmpresaId`, no el nombre. El número de aceptados **no se guarda**: se calcula con `COUNT(*)` al validar vacantes, para que no se desincronice. |

**Desnormalización consciente:**
- `Empresa.PracticantesHistoricos` incluye practicantes de antes del portal, que no son postulaciones. El procedimiento lo incrementa dentro de la misma transacción en que acepta a alguien.
- Las listas de **solo presentación** se guardan como JSON validado (`CHECK (ISJSON(...) = 1)`): funciones, documentos y beneficios de la oferta, y experiencia, proyectos y certificaciones del perfil. No participan en filtros ni en JOIN, y se muestran tal cual. Si mañana hubiera que filtrar por alguna, se extrae a una tabla puente igual que las habilidades.

## 4. Cómo el modelo soporta las consultas analíticas

Dos decisiones del modelo hacen posibles los reportes de `sql/07_consultas_analiticas.sql`:

1. **El historial fechado en `Auditoria.PostulacionHistorial`**: sin él solo existiría el estado actual. Con él se reconstruye el proceso completo con `LAG()`.
2. **Las tablas puente**: permiten agrupar y particionar por carrera o habilidad (`PARTITION BY CarreraId`), cosa que un arreglo de texto no permite.

| # | Pregunta de negocio | Técnica |
|---|---|---|
| 1 | ¿Qué empresas reciben más postulaciones y cuál es su tasa de aceptación? | CTE + `RANK()` + `SUM() OVER ()` |
| 2 | ¿Cuántos días tarda cada empresa en pasar de una etapa a la siguiente? | CTE + `LAG()` sobre la auditoría |
| 3 | ¿Cómo evolucionan las postulaciones mes a mes? | `SUM() OVER (ORDER BY … ROWS UNBOUNDED PRECEDING)` + `LAG()` |
| 4 | ¿Qué carreras llegan más lejos en los procesos de selección? | Dos CTE (embudo) + `DENSE_RANK()` |
| 5 | ¿Cuáles son las 2 ofertas más demandadas de cada carrera? | `ROW_NUMBER() OVER (PARTITION BY carrera)` |
| 6 | ¿Qué estudiantes son los más activos? | `NTILE(4)` |
| 7 | ¿A quién llega un estudiante en 3 saltos de su red? | **CTE recursiva** sobre `Academico.Conexion` |

Ejemplo de resultado de la consulta 2, con los datos de prueba:

| Empresa | Transición | Casos | Días promedio |
|---|---|---|---|
| Forestal Manu | postulado → revision | 11 | 4.3 |
| Forestal Manu | revision → entrevista | 5 | 7.5 |
| Forestal Manu | entrevista → aceptado | 3 | 4.8 |

## 5. Índices pensados para las consultas

| Índice | Para qué |
|---|---|
| `IX_PostulacionHistorial_Postulacion (PostulacionId, FechaHora)` | El `PARTITION BY PostulacionId ORDER BY FechaHora` de `LAG()` |
| `IX_Postulacion_OfertaEstado (OfertaId, Estado)` | Contar aceptados por oferta al validar vacantes |
| `IX_OfertaCarrera_Carrera (CarreraId)` | Buscar ofertas de una carrera (la PK empieza por `OfertaId`) |
| `IX_Oferta_Vigentes (FechaLimite) WHERE Activa = 1` | Índice filtrado para el listado de ofertas abiertas |
| `IX_Notificacion_NoLeidas (UsuarioId) WHERE LeidaEn IS NULL` | El contador de la campana de notificaciones |
