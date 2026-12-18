# Fase 2 · Matriz de reglas de negocio y operaciones ACID

**Scripts:** `sql/04_triggers_auditoria.sql`, `sql/05_procedimientos_acid.sql`
**Pruebas:** `sql/08_pruebas.sql` (56 pruebas, todas correctas)

## 1. Las tres operaciones más críticas

| # | Operación | Quién la ejecuta | Procedimiento | Por qué es crítica |
|---|---|---|---|---|
| 1 | Postular a una oferta | Estudiante o egresado | `Bolsa.usp_Postular` | Es la acción central del portal. Debe respetar requisitos, vacantes y plazos |
| 2 | Cambiar el estado de una postulación (hasta aceptar) | Empresa dueña de la oferta o admin | `Bolsa.usp_CambiarEstadoPostulacion` | Decide quién obtiene la práctica. Al cubrir la última vacante cierra la convocatoria |
| 3 | Verificar o rechazar una empresa | Administrador | `Bolsa.usp_VerificarEmpresa` | Es el filtro de confianza de la universidad: sin verificación no se publica |

Todas siguen el mismo patrón:

```sql
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;
        -- validaciones: IF <regla rota> THROW 50xxx, N'mensaje', 1;
        -- escrituras en varias tablas
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    EXEC Auditoria.usp_RegistrarError ...;   -- después del ROLLBACK, para que no se deshaga
    THROW;                                   -- la aplicación recibe el mensaje original
END CATCH
```

## 2. El recorrido de una transacción

Las tres operaciones siguen el mismo camino. Si una regla falla, el CATCH deshace todo y deja constancia del error:

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
flowchart TD
    A([EXEC usp_...]) --> B[SET XACT_ABORT ON<br/>BEGIN TRY]
    B --> C[BEGIN TRANSACTION]
    C --> D[Leer y bloquear filas<br/>UPDLOCK · HOLDLOCK]
    D --> E{¿Se cumplen<br/>las reglas?}
    E -->|sí| F[Escribir en varias tablas]
    F --> G[[Triggers AFTER<br/>escriben en Auditoria]]
    G --> H([COMMIT])
    E -->|no · THROW 50xxx| X[BEGIN CATCH]
    F -.->|error inesperado| X
    X --> R([ROLLBACK de todo])
    R --> L[(Auditoria.ErrorTransaccion)]
    L --> T([THROW al cliente])

    classDef paso fill:#ffffff,stroke:#4f6f68,stroke-width:1.5px,color:#0f2e28
    classDef ok fill:#00463c,stroke:#00463c,color:#ffffff,font-weight:bold
    classDef bad fill:#ff6f59,stroke:#c2412e,color:#ffffff,font-weight:bold
    classDef aud fill:#fff0c7,stroke:#b77900,stroke-width:2px,color:#3d2a00
    classDef dec fill:#e6f5c8,stroke:#00463c,stroke-width:2px,color:#0f2e28
    class A,B,C,D,F paso
    class E dec
    class G,L aud
    class H ok
    class X,R,T bad
    linkStyle 4,5,6 stroke:#2e9e5b,stroke-width:3px
    linkStyle 7,8,9,10,11 stroke:#ff6f59,stroke-width:2.5px
```

### Estados de una postulación

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
stateDiagram-v2
    direction LR
    [*] --> postulado: usp_Postular
    postulado --> revision
    revision --> entrevista
    entrevista --> aceptado: hay vacante
    postulado --> rechazado: con motivo
    revision --> rechazado: con motivo
    entrevista --> rechazado: motivo o vacantes cubiertas
    postulado --> retirado: DELETE convertido por INSTEAD OF
    aceptado --> [*]
    rechazado --> [*]
    retirado --> [*]

    classDef abierto fill:#e6f5c8,stroke:#00463c,stroke-width:2px,color:#0f2e28
    classDef ok fill:#00463c,stroke:#00463c,color:#ffffff,font-weight:bold
    classDef cerrado fill:#ffe3de,stroke:#ff6f59,stroke-width:2px,color:#5a1a10
    class postulado,revision,entrevista abierto
    class aceptado ok
    class rechazado,retirado cerrado
```

Cada flecha de este diagrama deja una fila en `Auditoria.PostulacionHistorial`. No se puede retroceder ni saltar de `postulado` a `aceptado`.

### Aceptar al último postulante, paso a paso

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
sequenceDiagram
    autonumber
    actor Emp as Empresa
    participant SP as usp_CambiarEstadoPostulacion
    participant B as Esquema Bolsa
    participant A as Esquema Auditoria
    Emp->>SP: aceptar postulación
    rect rgba(46, 158, 91, 0.12)
    Note over SP,A: BEGIN TRANSACTION
    SP->>B: SELECT Postulacion y Oferta WITH (UPDLOCK, HOLDLOCK)
    SP->>SP: valida dueño, transición y vacantes
    SP->>B: UPDATE Postulacion → aceptado
    B-->>A: trigger AFTER → PostulacionHistorial
    SP->>B: UPDATE Empresa.PracticantesHistoricos + 1
    SP->>B: UPDATE Oferta.Activa = 0
    SP->>B: UPDATE demás postulaciones → rechazado
    B-->>A: trigger AFTER → un evento por postulación
    SP->>B: INSERT Notificacion a cada estudiante
    Note over SP,A: COMMIT
    end
    SP-->>Emp: listo
    Note over Emp,A: Si algo falla: ROLLBACK de todo y registro en Auditoria.ErrorTransaccion
```

Para ver las tres operaciones animadas, con éxito o con cada ROLLBACK, abre la [página interactiva de diagramas](diagramas.html#fase-2).

## 3. Análisis ACID por operación

### Operación 1 · Postular a una oferta (`Bolsa.usp_Postular`)

**Tablas afectadas en la misma transacción**

| Tabla | Esquema | Acción |
|---|---|---|
| `Postulacion` | Bolsa | INSERT de la postulación con el CV vigente del estudiante |
| `PostulacionHistorial` | Auditoria | INSERT del evento «Postulación enviada» (trigger AFTER) |
| `Notificacion` | Bolsa | INSERT del aviso al representante de la empresa |
| `Usuario`, `Oferta`, `Empresa`, `OfertaCarrera` | Academico / Bolsa | Lectura. La oferta se lee con `UPDLOCK, HOLDLOCK` |

**Condiciones que provocan ROLLBACK**

| Código | Condición |
|---|---|
| 50101 | El usuario no existe o su cuenta está inactiva |
| 50102 | El usuario no es estudiante ni egresado |
| 50103 | No ha subido su CV |
| 50104 | La oferta no existe |
| 50105 | La oferta está pausada o la empresa no está verificada |
| 50106 | La fecha límite ya pasó |
| 50107 | La oferta es solo para egresados y el usuario es estudiante |
| 50108 | El estudiante no llega al ciclo mínimo |
| 50109 | La oferta no está dirigida a su carrera |
| 50110 | Las vacantes ya están cubiertas |
| 50111 | Ya postuló a esa oferta (además lo garantiza `UQ_Postulacion_OfertaEstudiante`) |

**Cómo se cumple ACID**
- **Atomicidad:** la postulación, su evento de auditoría y el aviso se guardan juntos o no se guarda ninguno.
- **Consistencia:** las reglas de la tabla anterior, más los `CHECK`, `UNIQUE` y claves foráneas.
- **Aislamiento:** la fila de la oferta se bloquea con `UPDLOCK, HOLDLOCK` hasta el COMMIT. Así nadie cubre la última vacante ni cierra la oferta en medio de la postulación.
- **Durabilidad:** tras el COMMIT, el registro de transacciones de SQL Server garantiza que los datos persisten. Los intentos fallidos quedan en `Auditoria.ErrorTransaccion`.

### Operación 2 · Cambiar el estado de una postulación (`Bolsa.usp_CambiarEstadoPostulacion`)

Flujo permitido: `postulado → revision → entrevista → aceptado`. Se puede pasar a `rechazado` desde cualquier estado abierto.

**Tablas afectadas en la misma transacción**

| Tabla | Esquema | Acción |
|---|---|---|
| `Postulacion` | Bolsa | UPDATE del estado. Si se cubre la última vacante, UPDATE masivo de las demás postulaciones abiertas a `rechazado` |
| `PostulacionHistorial` | Auditoria | INSERT de un evento por cada postulación que cambia (trigger AFTER, multi-fila), con la nota |
| `Notificacion` | Bolsa | INSERT del aviso a cada estudiante afectado |
| `Oferta` | Bolsa | UPDATE `Activa = 0` al cubrir la última vacante |
| `Empresa` | Bolsa | UPDATE `PracticantesHistoricos + 1` al aceptar |

**Condiciones que provocan ROLLBACK**

| Código | Condición |
|---|---|
| 50201 | El estado pedido no existe |
| 50202 | La postulación no existe |
| 50203 | Quien ejecuta no es el dueño de la empresa de la oferta ni un admin |
| 50204 | La empresa no está verificada |
| 50205 | La postulación ya está cerrada (aceptado, rechazado o retirado) |
| 50206 | El proceso retrocede o repite un estado |
| 50207 | Se intenta aceptar a alguien que no pasó por la entrevista |
| 50208 | Se rechaza sin indicar el motivo |
| 50209 | Las vacantes ya están cubiertas |

**Por qué necesita una transacción:** aceptar al último postulante cambia hasta 5 tablas (la postulación, las demás postulaciones, la oferta, la empresa y las notificaciones). Si fallara a la mitad, podría quedar una oferta cerrada con postulantes "en entrevista", o un practicante contado sin estar aceptado. Además, la postulación y la oferta se bloquean para que dos empresas o dos pestañas no acepten a la vez la última vacante.

### Operación 3 · Verificar o rechazar una empresa (`Bolsa.usp_VerificarEmpresa`)

**Tablas afectadas en la misma transacción**

| Tabla | Esquema | Acción |
|---|---|---|
| `Empresa` | Bolsa | UPDATE de `Estado` y `NotaRevision` |
| `EmpresaHistorial` | Auditoria | INSERT del cambio de estado con el admin que lo hizo (trigger AFTER) |
| `Oferta` | Bolsa | UPDATE `Activa = 0` de todas sus ofertas si se rechaza |
| `Notificacion` | Bolsa | INSERT del aviso al representante |

**Condiciones que provocan ROLLBACK**

| Código | Condición |
|---|---|
| 50301 | El estado pedido no es `verificada` ni `rechazada` |
| 50302 | Quien ejecuta no es un admin activo |
| 50303 | La empresa no existe |
| 50304 | La empresa ya tiene ese estado |
| 50305 | Se intenta verificar con un **RUC inválido**: prefijo distinto de 10/15/16/17/20 o dígito verificador SUNAT (módulo 11) incorrecto (`Bolsa.fn_RucValido`) |
| 50306 | Se rechaza sin indicar el motivo |

## 4. Matriz de reglas de negocio

| ID | Regla | Dónde se implementa | Tipo |
|---|---|---|---|
| RN-01 | Estudiantes, egresados, docentes y admins se registran con correo `@unamad.edu.pe` | `CK_Usuario_CorreoInstitucional` | CHECK |
| RN-02 | Un correo y un código de estudiante no se repiten | `UQ_Usuario_Correo`, `UX_Usuario_CodigoEstudiante` | UNIQUE |
| RN-03 | Un usuario empresa administra una sola empresa | `UX_Empresa_Propietario` (índice único filtrado) | UNIQUE |
| RN-04 | El RUC tiene 11 dígitos y no se repite | `CK_Empresa_Ruc`, `UQ_Empresa_Ruc` | CHECK / UNIQUE |
| RN-05 | Solo se verifica una empresa con RUC válido según SUNAT | `usp_VerificarEmpresa` + `fn_RucValido` | Procedimiento |
| RN-06 | Una empresa no puede autoverificarse | `DENY UPDATE (Estado)` a `rol_empresa` + `DENY EXECUTE usp_VerificarEmpresa` | Permiso |
| RN-07 | Solo publican y reciben postulantes las empresas verificadas | `usp_Postular` (50105), `vOfertaPublica` | Procedimiento / Vista |
| RN-08 | Solo estudiantes y egresados postulan | `usp_Postular` (50102) + `DENY EXECUTE` a docente y empresa | Procedimiento / Permiso |
| RN-09 | Para postular se necesita CV | `usp_Postular` (50103) | Procedimiento |
| RN-10 | No se postula después de la fecha límite | `usp_Postular` (50106) | Procedimiento |
| RN-11 | Las ofertas «solo egresados», el ciclo mínimo y la carrera se respetan | `usp_Postular` (50107, 50108, 50109) | Procedimiento |
| RN-12 | Una sola postulación por estudiante y oferta | `UQ_Postulacion_OfertaEstudiante` + `usp_Postular` (50111) | UNIQUE / Procedimiento |
| RN-13 | No se aceptan más postulantes que vacantes | `usp_CambiarEstadoPostulacion` (50209) con bloqueo `UPDLOCK, HOLDLOCK` | Procedimiento |
| RN-14 | El proceso de selección no retrocede y solo se acepta tras la entrevista | `usp_CambiarEstadoPostulacion` (50205, 50206, 50207) | Procedimiento |
| RN-15 | Todo rechazo tiene motivo | `usp_CambiarEstadoPostulacion` (50208), `usp_VerificarEmpresa` (50306) | Procedimiento |
| RN-16 | Al cubrir la última vacante, la oferta se cierra y se avisa a los demás | `usp_CambiarEstadoPostulacion` | Procedimiento |
| RN-17 | Una postulación solo se retira mientras está en «postulado», y nunca se borra | `trg_Postulacion_BajaLogica` (INSTEAD OF DELETE) | Trigger |
| RN-18 | Una oferta con postulaciones no se borra: se desactiva | `trg_Oferta_Eliminar` (INSTEAD OF DELETE) | Trigger |
| RN-19 | Solo el admin destaca ofertas en portada | `DENY UPDATE (Destacada)` a `rol_empresa` | Permiso |
| RN-20 | Nadie se cambia su propio rol, y todo cambio de rol queda registrado | `DENY UPDATE (Rol)` + `trg_Usuario_CambioRol` (AFTER) | Permiso / Trigger |
| RN-21 | El rastro de auditoría no se modifica ni se borra | Triggers INSTEAD OF UPDATE, DELETE en `Auditoria` + `DENY` | Trigger / Permiso |

## 5. Estrategia de auditoría

### Tablas que requieren inmutabilidad o rastreo estricto

| Tabla | Qué se rastrea | Por qué |
|---|---|---|
| `Bolsa.Postulacion` | Cada cambio de estado → `Auditoria.PostulacionHistorial` | Es la línea de tiempo que ve el estudiante y la evidencia ante un reclamo ("me rechazaron sin entrevista") |
| `Bolsa.Empresa` | Alta, verificación/rechazo y cambios de RUC o razón social → `Auditoria.EmpresaHistorial` | La universidad responde por las empresas que avala: debe saber quién las verificó y cuándo |
| `Academico.Usuario` | Cambios de rol → `Auditoria.UsuarioRolHistorial` | Dar el rol de admin es la operación de mayor riesgo del sistema |
| Todas las operaciones | Errores de cada ROLLBACK → `Auditoria.ErrorTransaccion` | Permite detectar abusos (p. ej. alguien que intenta verificar empresas sin permiso) |
| Las 4 tablas de `Auditoria` | **Inmutables**: solo INSERT | Un registro de auditoría que se puede editar no sirve como evidencia |

Cada fila de auditoría guarda **dos identidades**:
- `UsuarioAppId`: el usuario del portal. El procedimiento lo pone con `sp_set_session_context` y el trigger lo lee con `SESSION_CONTEXT(N'UsuarioId')`.
- `UsuarioBD`: el login de SQL Server (`ORIGINAL_LOGIN()`), que no cambia aunque se use `EXECUTE AS`.

### Dónde va cada trigger y por qué

| Trigger | Tabla | Tipo | Justificación |
|---|---|---|---|
| `trg_Postulacion_Historial` | `Bolsa.Postulacion` | **AFTER** INSERT, UPDATE | Registra lo que **ya ocurrió**. Es AFTER porque solo debe registrar cambios que pasaron todas las restricciones. Maneja varias filas a la vez (el cierre automático rechaza a muchos en un solo UPDATE) |
| `trg_Empresa_Historial` | `Bolsa.Empresa` | **AFTER** INSERT, UPDATE | Igual: registra alta, cambios de estado y de RUC o razón social |
| `trg_Usuario_CambioRol` | `Academico.Usuario` | **AFTER** UPDATE | Solo actúa si cambió `Rol` (`IF NOT UPDATE(Rol) RETURN`) |
| `trg_Postulacion_BajaLogica` | `Bolsa.Postulacion` | **INSTEAD OF** DELETE | **Reemplaza** el borrado por `Estado = 'retirado'`. No se pierde la fila ni su historial, y el AFTER UPDATE registra el retiro |
| `trg_Oferta_Eliminar` | `Bolsa.Oferta` | **INSTEAD OF** DELETE | Si la oferta tiene postulaciones, la desactiva en lugar de borrarla. Si no tiene, la borra de verdad |
| `trg_*_Inmutable` (4) | Tablas de `Auditoria` | **INSTEAD OF** UPDATE, DELETE | **Impide** la operación con `THROW`, incluso para `dbo`. Para saltárselo habría que deshabilitar el trigger, y `ALTER` está denegado a admin y auditor |

**Por qué INSTEAD OF y no AFTER para la inmutabilidad:** un AFTER tendría que dejar que el UPDATE o DELETE se ejecute y luego deshacerlo. El INSTEAD OF nunca toca la fila, así que el error se da antes de modificar nada.

**Decisión de diseño:** las notificaciones se crean **dentro de los procedimientos** y no con triggers. Así quedan en la misma transacción visible y el mensaje puede usar datos que solo conoce el procedimiento, como el motivo del rechazo.
