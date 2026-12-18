# Fase 1 · Delimitación de esquemas y gobernanza

**Proyecto:** TalentoMDD, portal de empleabilidad de la UNAMAD
**Motor:** SQL Server 2019 o superior
**Scripts:** `sql/01_esquemas.sql`, `sql/02_tablas.sql`, `sql/03_seguridad_roles.sql`

## 1. Los tres esquemas

| Esquema | Responsabilidad | Tablas |
|---|---|---|
| **Academico** | Personas y estructura universitaria | `Facultad`, `Carrera`, `Usuario`, `Habilidad`, `UsuarioHabilidad`, `Conexion` |
| **Bolsa** | Bolsa de trabajo: el negocio principal | `Empresa`, `Oferta`, `OfertaCarrera`, `OfertaHabilidad`, `Postulacion`, `OfertaGuardada`, `Notificacion`, `Noticia` |
| **Auditoria** | Rastro inmutable de lo que pasó y quién lo hizo | `PostulacionHistorial`, `EmpresaHistorial`, `UsuarioRolHistorial`, `ErrorTransaccion` |

### Integridad cruzada entre esquemas

Las claves foráneas cruzan los esquemas, así que un esquema no puede quedar con datos huérfanos del otro:

| Desde (hija) | Hacia (padre) | Qué garantiza |
|---|---|---|
| `Bolsa.Empresa.PropietarioId` | `Academico.Usuario` | Toda empresa la administra un usuario real |
| `Bolsa.Postulacion.EstudianteId` | `Academico.Usuario` | Solo postulan usuarios existentes |
| `Bolsa.OfertaCarrera.CarreraId` | `Academico.Carrera` | Una oferta solo apunta a carreras que existen |
| `Bolsa.OfertaHabilidad.HabilidadId` | `Academico.Habilidad` | Habilidades del mismo catálogo que los perfiles |
| `Auditoria.PostulacionHistorial.PostulacionId` | `Bolsa.Postulacion` | Cada evento de auditoría pertenece a una postulación real |
| `Auditoria.EmpresaHistorial.EmpresaId` | `Bolsa.Empresa` | Igual, para las empresas |
| `Auditoria.UsuarioRolHistorial.UsuarioId` | `Academico.Usuario` | Igual, para los cambios de rol |

Las FK hacia `Auditoria` **no tienen** `ON DELETE CASCADE`: borrar una postulación o una empresa no puede borrar su historial.

### Mapa de los esquemas

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
flowchart LR
    subgraph AC["Academico · personas"]
        direction TB
        FAC[Facultad] --> CAR[Carrera]
        CAR --> USR[Usuario]
        HAB[Habilidad]
    end
    subgraph BO["Bolsa · negocio"]
        direction TB
        EMP[Empresa] --> OFE[Oferta]
        OFE --> OC[OfertaCarrera]
        OFE --> POS[Postulacion]
    end
    subgraph AU["Auditoria · solo INSERT"]
        direction TB
        PH[PostulacionHistorial]
        EH[EmpresaHistorial]
        RH[UsuarioRolHistorial]
        ET[ErrorTransaccion]
    end
    USR ==>|PropietarioId| EMP
    USR ==>|EstudianteId| POS
    CAR ==>|CarreraId| OC
    HAB ==>|HabilidadId| OFE
    POS ==>|PostulacionId| PH
    EMP ==>|EmpresaId| EH
    USR ==>|UsuarioId| RH

    classDef acad fill:#e6f5c8,stroke:#00463c,stroke-width:2px,color:#0f2e28
    classDef bolsa fill:#d9efff,stroke:#0a5cff,stroke-width:2px,color:#0b2a55
    classDef aud fill:#fff0c7,stroke:#b77900,stroke-width:2px,color:#3d2a00
    class FAC,CAR,USR,HAB acad
    class EMP,OFE,OC,POS bolsa
    class PH,EH,RH,ET aud
    style AC fill:#f3faec,stroke:#00463c,stroke-width:2px
    style BO fill:#eef7ff,stroke:#0a5cff,stroke-width:2px
    style AU fill:#fff8e3,stroke:#b77900,stroke-width:2px
    linkStyle 0,1,2,3,4 stroke:#9db3ad,stroke-width:1.5px
    linkStyle 5,6,7,8,9,10,11 stroke:#00463c,stroke-width:3px
```

Las flechas gruesas son las claves foráneas que cruzan de un esquema a otro (`OfertaHabilidad` aparece aquí como la relación Habilidad → Oferta).

## 2. Roles (gobernanza)

| Rol de base de datos | Quién es en el portal | Qué puede hacer |
|---|---|---|
| `rol_estudiante` | Estudiantes y egresados | Ver ofertas y empresas verificadas, ver el directorio, postular y retirar su postulación (por procedimiento) |
| `rol_docente` | Docentes | Ver ofertas, empresas y el directorio de la comunidad. No postula |
| `rol_empresa` | Representante de una empresa | Ver catálogos y ofertas públicas y evaluar a sus postulantes (por procedimiento) |
| `rol_admin` | Oficina de Empleabilidad | Gestionar los esquemas `Academico` y `Bolsa`, verificar empresas y leer la auditoría |
| `rol_auditor` | Control interno | Solo lectura de `Auditoria` y de las postulaciones para cruzarlas |

Las escrituras de negocio se hacen **solo con procedimientos almacenados**. Los procedimientos, las tablas y las vistas son de `dbo`, así que el encadenamiento de propiedad deja que el procedimiento escriba aunque el rol tenga `DENY` directo sobre la tabla.

## 3. Mapa conceptual: esquemas, roles y DENY

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Inter, Segoe UI, Helvetica, sans-serif","fontSize":"14px","primaryColor":"#e6f5c8","primaryTextColor":"#0f2e28","primaryBorderColor":"#00463c","secondaryColor":"#d9efff","tertiaryColor":"#fff0c7","lineColor":"#4f6f68","clusterBkg":"#f6fbf2","clusterBorder":"#00463c","edgeLabelBackground":"#ffffff","attributeBackgroundColorOdd":"#ffffff","attributeBackgroundColorEven":"#f3faec","actorBkg":"#00463c","actorTextColor":"#ffffff","actorBorder":"#00463c","actorLineColor":"#4f6f68","signalColor":"#0f2e28","signalTextColor":"#0f2e28","noteBkgColor":"#fff0c7","noteBorderColor":"#b77900","noteTextColor":"#3d2a00","labelBoxBkgColor":"#e6f5c8","stateLabelColor":"#0f2e28","transitionColor":"#4f6f68"}}}%%
flowchart LR
    RE([rol_estudiante])
    RD([rol_docente])
    REM([rol_empresa])
    RA([rol_admin])
    RAU([rol_auditor])

    subgraph AC["Academico"]
        U[("Usuario<br/>ClaveHash · Telefono · CvRuta")]
        VD[["vDirectorio"]]
    end
    subgraph BO["Bolsa"]
        E[("Empresa<br/>Ruc · Estado · contacto privado")]
        O[("Oferta<br/>Destacada")]
        P[("Postulacion")]
        VE[["vOfertaPublica · vEmpresaPublica"]]
        SP{{"usp_Postular · usp_CambiarEstadoPostulacion · usp_VerificarEmpresa"}}
    end
    subgraph AU["Auditoria"]
        H[("Historiales · ErrorTransaccion")]
    end

    RE -->|SELECT| VE
    RE -->|SELECT| VD
    RE -->|EXECUTE| SP
    RD -->|SELECT| VE
    RD -->|SELECT| VD
    REM -->|SELECT| VE
    REM -->|EXECUTE| SP
    RA -->|CRUD + EXECUTE| AC
    RA -->|CRUD + EXECUTE| BO
    RA -->|SELECT| H
    RAU -->|SELECT| H
    RAU -->|SELECT| P

    RE -.->|DENY datos sensibles| U
    RE -.->|DENY Ruc y contacto| E
    RE -.->|DENY escribir| P
    RE -.->|DENY todo| H
    RD -.->|DENY usp_Postular| SP
    RD -.->|DENY SELECT| P
    RD -.->|DENY todo| H
    REM -.->|DENY UPDATE Estado| E
    REM -.->|DENY UPDATE Destacada| O
    REM -.->|DENY datos sensibles| U
    REM -.->|DENY todo| H
    RA -.->|DENY ClaveHash| U
    RA -.->|DENY escribir · ALTER| H
    RAU -.->|DENY escribir · EXECUTE| BO
    RAU -.->|DENY escribir · ALTER| H

    classDef rol fill:#00463c,stroke:#00463c,color:#ffffff,font-weight:bold
    classDef acad fill:#e6f5c8,stroke:#00463c,stroke-width:2px,color:#0f2e28
    classDef bolsa fill:#d9efff,stroke:#0a5cff,stroke-width:2px,color:#0b2a55
    classDef aud fill:#fff0c7,stroke:#b77900,stroke-width:2px,color:#3d2a00
    classDef sens fill:#ffe3de,stroke:#ff6f59,stroke-width:2px,color:#5a1a10
    class RE,RD,REM,RA,RAU rol
    class VD acad
    class P,VE,SP bolsa
    class H aud
    class U,E,O sens
    style AC fill:#f3faec,stroke:#00463c,stroke-width:2px
    style BO fill:#eef7ff,stroke:#0a5cff,stroke-width:2px
    style AU fill:#fff8e3,stroke:#b77900,stroke-width:2px
    linkStyle 0,1,2,3,4,5,6,7,8,9,10,11 stroke:#2e9e5b,stroke-width:2.5px
    linkStyle 12,13,14,15,16,17,18,19,20,21,22,23,24,25,26 stroke:#ff6f59,stroke-width:2px
```

Verde continuo: permiso concedido (`GRANT`). Coral punteado: denegación explícita (`DENY`). En rojo claro, los objetos con información sensible.

Para verlo en movimiento, rol por rol, abre la [página interactiva de diagramas](diagramas.html).

## 4. Matriz de denegaciones (DENY) sobre información sensible

| # | Información sensible | DENY | Roles afectados | Motivo |
|---|---|---|---|---|
| 1 | `Academico.Usuario.ClaveHash` | `SELECT`, `UPDATE` | **Todos**, incluido `rol_admin` | Ninguna persona necesita ver ni editar el hash de una contraseña |
| 2 | `Usuario.Telefono`, `CvRuta`, `CodigoEstudiante` | `SELECT` | estudiante, docente, empresa, auditor | Datos personales: la empresa solo ve el CV de quien postuló a su oferta, y lo obtiene por procedimiento |
| 3 | `Usuario.Rol`, `Correo`, `Activo` | `UPDATE` | estudiante, docente, empresa | Nadie se autoasigna el rol de admin ni reactiva una cuenta bloqueada |
| 4 | `Bolsa.Empresa.Ruc`, `RepCorreo`, `RepTelefono`, `NotaRevision` | `SELECT` | estudiante, docente | Datos tributarios, contacto privado y notas internas de la verificación |
| 5 | `Empresa.Estado`, `NotaRevision`, `PropietarioId`, `PracticantesHistoricos` | `UPDATE` | empresa | Una empresa no puede autoverificarse ni inflar su historial |
| 6 | `Bolsa.Oferta.Destacada` | `UPDATE` | empresa | Solo la universidad decide qué ofertas salen en portada |
| 7 | `Bolsa.Postulacion` | `INSERT`, `UPDATE`, `DELETE` | estudiante, docente, empresa | Toda postulación pasa por un procedimiento con validaciones y auditoría |
| 8 | `Bolsa.Postulacion` | `SELECT` | docente | El docente no participa en los procesos de selección |
| 9 | Esquema `Auditoria` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` | estudiante, docente, empresa | El rastro de auditoría no es visible para los usuarios del portal |
| 10 | Esquema `Auditoria` | `INSERT`, `UPDATE`, `DELETE`, `ALTER` | admin, auditor | **Inmutabilidad**: ni el administrador altera la auditoría ni puede deshabilitar sus triggers |
| 11 | Esquemas `Academico` y `Bolsa` | `INSERT`, `UPDATE`, `DELETE`, `EXECUTE` | auditor | El auditor es de solo lectura |
| 12 | `Bolsa.usp_Postular`, `Bolsa.usp_RetirarPostulacion` | `EXECUTE` | docente, empresa | Solo estudiantes y egresados postulan o retiran postulaciones |
| 13 | `Bolsa.usp_CambiarEstadoPostulacion` | `EXECUTE` | estudiante, docente | Solo la empresa (o el admin) evalúa a los postulantes |
| 14 | `Bolsa.usp_VerificarEmpresa` | `EXECUTE` | estudiante, docente, empresa | Solo el administrador verifica empresas |

Los DENY 12 a 14 se declaran en `sql/05_procedimientos_acid.sql`, después de crear los procedimientos.

**Inicio de sesión.** Antes de saber quién es la persona, la aplicación usa `rol_acceso`, un rol técnico que no lee ninguna tabla: solo puede ejecutar `Academico.usp_IniciarSesion` y `Academico.usp_MiCuenta`. La contraseña se compara dentro de la base y su hash nunca sale.

## 5. Cómo se comprueba

`sql/08_pruebas.sql` usa usuarios de demostración sin login (`demo_estudiante`, `demo_empresa`, `demo_admin`, etc.) y `EXECUTE AS USER` para demostrar que cada DENY devuelve el error 229/230 de permiso denegado.
