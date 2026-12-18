/* =====================================================================
   TalentoMDD · 02 · Tablas (Fase 1 y Fase 3)

   Decisiones de diseño:
   · Claves INT IDENTITY: pequeñas y legibles.
   · Listas cerradas de valores (roles, estados): VARCHAR + CHECK.
   · Listas que se usan en filtros y JOIN: tablas puente
     (OfertaCarrera, OfertaHabilidad, UsuarioHabilidad).
   · Listas que solo se muestran: NVARCHAR(MAX) con CHECK (ISJSON(...) = 1).
   · Fechas: DATETIME2(0).
   · Contraseñas: solo se guarda el hash, en Academico.Usuario.

   Las claves foráneas entre esquemas (Bolsa → Academico, Auditoria → Bolsa)
   aseguran la integridad cruzada.
   ===================================================================== */
USE TalentoMDD;
GO

/* ---------------------------------------------------------------------
   Esquema Academico
   --------------------------------------------------------------------- */
CREATE TABLE Academico.Facultad (
    FacultadId  INT IDENTITY(1,1) CONSTRAINT PK_Facultad PRIMARY KEY,
    Codigo      VARCHAR(10)   NOT NULL CONSTRAINT UQ_Facultad_Codigo UNIQUE,
    Nombre      NVARCHAR(150) NOT NULL
);

CREATE TABLE Academico.Carrera (
    CarreraId   INT IDENTITY(1,1) CONSTRAINT PK_Carrera PRIMARY KEY,
    FacultadId  INT           NOT NULL CONSTRAINT FK_Carrera_Facultad REFERENCES Academico.Facultad (FacultadId),
    Codigo      VARCHAR(10)   NOT NULL CONSTRAINT UQ_Carrera_Codigo UNIQUE,
    Nombre      NVARCHAR(150) NOT NULL,
    Icono       VARCHAR(40)   NOT NULL CONSTRAINT DF_Carrera_Icono DEFAULT ('school')
);

CREATE TABLE Academico.Usuario (
    UsuarioId        INT IDENTITY(1,1) CONSTRAINT PK_Usuario PRIMARY KEY,
    Rol              VARCHAR(10)   NOT NULL CONSTRAINT DF_Usuario_Rol DEFAULT ('estudiante')
                     CONSTRAINT CK_Usuario_Rol CHECK (Rol IN ('estudiante', 'egresado', 'docente', 'empresa', 'admin', 'auditor')),
    Nombres          NVARCHAR(80)  NOT NULL,
    Apellidos        NVARCHAR(80)  NOT NULL,
    Correo           NVARCHAR(254) NOT NULL CONSTRAINT UQ_Usuario_Correo UNIQUE,
    ClaveHash        VARBINARY(64) NULL,               -- dato sensible: sal + hash, nadie lo lee
    CodigoEstudiante CHAR(8)       NULL,
    Telefono         VARCHAR(20)   NULL,               -- dato sensible
    CarreraId        INT           NULL CONSTRAINT FK_Usuario_Carrera REFERENCES Academico.Carrera (CarreraId),
    Ciclo            TINYINT       NULL CONSTRAINT CK_Usuario_Ciclo CHECK (Ciclo BETWEEN 1 AND 12),
    AnioEgreso       SMALLINT      NULL,
    Titular          NVARCHAR(200) NOT NULL CONSTRAINT DF_Usuario_Titular DEFAULT (N''),
    Ubicacion        NVARCHAR(120) NOT NULL CONSTRAINT DF_Usuario_Ubicacion DEFAULT (N'Puerto Maldonado, Madre de Dios'),
    AcercaDe         NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Usuario_AcercaDe DEFAULT (N''),
    Idiomas          NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Usuario_Idiomas DEFAULT (N'[{"name":"Español","level":"Nativo"}]'),
    Experiencia      NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Usuario_Experiencia DEFAULT (N'[]'),
    Proyectos        NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Usuario_Proyectos DEFAULT (N'[]'),
    Certificaciones  NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Usuario_Certificaciones DEFAULT (N'[]'),
    FotoUrl          NVARCHAR(400) NULL,
    PortadaUrl       NVARCHAR(400) NULL,
    CvRuta           NVARCHAR(400) NULL,               -- dato sensible
    CvNombre         NVARCHAR(200) NULL,
    Activo           BIT           NOT NULL CONSTRAINT DF_Usuario_Activo DEFAULT (1),
    CreadoEn         DATETIME2(0)  NOT NULL CONSTRAINT DF_Usuario_CreadoEn DEFAULT (SYSDATETIME()),
    ActualizadoEn    DATETIME2(0)  NOT NULL CONSTRAINT DF_Usuario_ActualizadoEn DEFAULT (SYSDATETIME()),
    -- Regla de negocio: estudiantes, egresados, docentes y admins usan el correo institucional
    CONSTRAINT CK_Usuario_CorreoInstitucional CHECK (Rol = 'empresa' OR Correo LIKE N'%_@unamad.edu.pe'),
    CONSTRAINT CK_Usuario_CodigoEstudiante CHECK (CodigoEstudiante NOT LIKE '%[^0-9]%'),
    CONSTRAINT CK_Usuario_Json CHECK (ISJSON(Idiomas) = 1 AND ISJSON(Experiencia) = 1
                                      AND ISJSON(Proyectos) = 1 AND ISJSON(Certificaciones) = 1)
);
CREATE UNIQUE INDEX UX_Usuario_CodigoEstudiante ON Academico.Usuario (CodigoEstudiante) WHERE CodigoEstudiante IS NOT NULL;
CREATE INDEX IX_Usuario_Carrera ON Academico.Usuario (CarreraId) INCLUDE (Rol);

CREATE TABLE Academico.Habilidad (
    HabilidadId INT IDENTITY(1,1) CONSTRAINT PK_Habilidad PRIMARY KEY,
    Nombre      NVARCHAR(60) NOT NULL CONSTRAINT UQ_Habilidad_Nombre UNIQUE
);

CREATE TABLE Academico.UsuarioHabilidad (
    UsuarioId   INT NOT NULL CONSTRAINT FK_UsuarioHabilidad_Usuario REFERENCES Academico.Usuario (UsuarioId) ON DELETE CASCADE,
    HabilidadId INT NOT NULL CONSTRAINT FK_UsuarioHabilidad_Habilidad REFERENCES Academico.Habilidad (HabilidadId),
    CONSTRAINT PK_UsuarioHabilidad PRIMARY KEY (UsuarioId, HabilidadId)
);

-- Comunidad: A sigue a B (la conexión mutua son dos filas)
CREATE TABLE Academico.Conexion (
    DeUsuarioId INT NOT NULL CONSTRAINT FK_Conexion_De REFERENCES Academico.Usuario (UsuarioId) ON DELETE CASCADE,
    AUsuarioId  INT NOT NULL CONSTRAINT FK_Conexion_A REFERENCES Academico.Usuario (UsuarioId),
    CreadoEn    DATETIME2(0) NOT NULL CONSTRAINT DF_Conexion_CreadoEn DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Conexion PRIMARY KEY (DeUsuarioId, AUsuarioId),
    CONSTRAINT CK_Conexion_NoAutoconexion CHECK (DeUsuarioId <> AUsuarioId)
);
GO

/* ---------------------------------------------------------------------
   Esquema Bolsa
   --------------------------------------------------------------------- */
CREATE TABLE Bolsa.Empresa (
    EmpresaId              INT IDENTITY(1,1) CONSTRAINT PK_Empresa PRIMARY KEY,
    Slug                   VARCHAR(120)  NOT NULL CONSTRAINT UQ_Empresa_Slug UNIQUE,
    PropietarioId          INT           NULL CONSTRAINT FK_Empresa_Propietario REFERENCES Academico.Usuario (UsuarioId),
    Estado                 VARCHAR(10)   NOT NULL CONSTRAINT DF_Empresa_Estado DEFAULT ('pendiente')
                           CONSTRAINT CK_Empresa_Estado CHECK (Estado IN ('pendiente', 'verificada', 'rechazada')),
    Nombre                 NVARCHAR(200) NOT NULL,
    NombreCorto            NVARCHAR(80)  NOT NULL,
    RazonSocial            NVARCHAR(200) NOT NULL,
    Ruc                    CHAR(11)      NOT NULL CONSTRAINT UQ_Empresa_Ruc UNIQUE,   -- dato sensible
    Sector                 NVARCHAR(120) NOT NULL,
    Descripcion            NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Empresa_Descripcion DEFAULT (N''),
    Direccion              NVARCHAR(250) NOT NULL CONSTRAINT DF_Empresa_Direccion DEFAULT (N''),
    Distrito               NVARCHAR(80)  NOT NULL CONSTRAINT DF_Empresa_Distrito DEFAULT (N'Tambopata'),
    Latitud                DECIMAL(9,6)  NULL,
    Longitud               DECIMAL(9,6)  NULL,
    Telefono               VARCHAR(20)   NOT NULL CONSTRAINT DF_Empresa_Telefono DEFAULT (''),
    Correo                 NVARCHAR(254) NOT NULL CONSTRAINT DF_Empresa_Correo DEFAULT (N''),
    SitioWeb               NVARCHAR(250) NOT NULL CONSTRAINT DF_Empresa_SitioWeb DEFAULT (N''),
    RepNombre              NVARCHAR(150) NOT NULL CONSTRAINT DF_Empresa_RepNombre DEFAULT (N''),
    RepCargo               NVARCHAR(100) NOT NULL CONSTRAINT DF_Empresa_RepCargo DEFAULT (N''),
    RepCorreo              NVARCHAR(254) NOT NULL CONSTRAINT DF_Empresa_RepCorreo DEFAULT (N''),   -- dato sensible
    RepTelefono            VARCHAR(20)   NOT NULL CONSTRAINT DF_Empresa_RepTelefono DEFAULT (''),   -- dato sensible
    AnioAlianza            SMALLINT      NOT NULL CONSTRAINT DF_Empresa_AnioAlianza DEFAULT (YEAR(SYSDATETIME())),
    PracticantesHistoricos INT           NOT NULL CONSTRAINT DF_Empresa_Practicantes DEFAULT (0)
                           CONSTRAINT CK_Empresa_Practicantes CHECK (PracticantesHistoricos >= 0),
    LogoUrl                NVARCHAR(400) NULL,
    PortadaUrl             NVARCHAR(400) NULL,
    Galeria                NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Empresa_Galeria DEFAULT (N'[]'),
    NotaRevision           NVARCHAR(500) NULL,                                                         -- dato interno
    CreadoEn               DATETIME2(0)  NOT NULL CONSTRAINT DF_Empresa_CreadoEn DEFAULT (SYSDATETIME()),
    ActualizadoEn          DATETIME2(0)  NOT NULL CONSTRAINT DF_Empresa_ActualizadoEn DEFAULT (SYSDATETIME()),
    CONSTRAINT CK_Empresa_Slug CHECK (Slug NOT LIKE '%[^a-z0-9-]%'),
    CONSTRAINT CK_Empresa_Ruc CHECK (Ruc NOT LIKE '%[^0-9]%' AND LEN(Ruc) = 11),
    CONSTRAINT CK_Empresa_Galeria CHECK (ISJSON(Galeria) = 1)
);
-- Regla: un usuario empresa administra una sola empresa
CREATE UNIQUE INDEX UX_Empresa_Propietario ON Bolsa.Empresa (PropietarioId) WHERE PropietarioId IS NOT NULL;
CREATE INDEX IX_Empresa_Estado ON Bolsa.Empresa (Estado);

CREATE TABLE Bolsa.Oferta (
    OfertaId      INT IDENTITY(1,1) CONSTRAINT PK_Oferta PRIMARY KEY,
    EmpresaId     INT           NOT NULL CONSTRAINT FK_Oferta_Empresa REFERENCES Bolsa.Empresa (EmpresaId),
    Tipo          VARCHAR(3)    NOT NULL CONSTRAINT CK_Oferta_Tipo CHECK (Tipo IN ('pre', 'pro', 'emp', 'vol')),
    Titulo        NVARCHAR(200) NOT NULL,
    Modalidad     NVARCHAR(10)  NOT NULL CONSTRAINT DF_Oferta_Modalidad DEFAULT (N'Presencial')
                  CONSTRAINT CK_Oferta_Modalidad CHECK (Modalidad IN (N'Presencial', N'Remoto', N'Híbrido')),
    Lugar         NVARCHAR(150) NULL,
    CicloMinimo   TINYINT       NULL CONSTRAINT CK_Oferta_CicloMinimo CHECK (CicloMinimo BETWEEN 1 AND 12),
    SoloEgresados BIT           NOT NULL CONSTRAINT DF_Oferta_SoloEgresados DEFAULT (0),
    Pago          NVARCHAR(80)  NOT NULL CONSTRAINT DF_Oferta_Pago DEFAULT (N''),
    Remunerada    BIT           NOT NULL CONSTRAINT DF_Oferta_Remunerada DEFAULT (1),
    Vacantes      INT           NOT NULL CONSTRAINT DF_Oferta_Vacantes DEFAULT (1) CONSTRAINT CK_Oferta_Vacantes CHECK (Vacantes > 0),
    FechaLimite   DATE          NOT NULL,
    Descripcion   NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Oferta_Descripcion DEFAULT (N''),
    Funciones     NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Oferta_Funciones DEFAULT (N'[]'),
    Idiomas       NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Oferta_Idiomas DEFAULT (N'[]'),
    Documentos    NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Oferta_Documentos DEFAULT (N'[]'),
    Beneficios    NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Oferta_Beneficios DEFAULT (N'[]'),
    Etapas        NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Oferta_Etapas DEFAULT (N'[]'),
    Horario       NVARCHAR(120) NOT NULL CONSTRAINT DF_Oferta_Horario DEFAULT (N''),
    Duracion      NVARCHAR(80)  NOT NULL CONSTRAINT DF_Oferta_Duracion DEFAULT (N''),
    Destacada     BIT           NOT NULL CONSTRAINT DF_Oferta_Destacada DEFAULT (0),   -- solo el admin la cambia
    Activa        BIT           NOT NULL CONSTRAINT DF_Oferta_Activa DEFAULT (1),
    CreadoEn      DATETIME2(0)  NOT NULL CONSTRAINT DF_Oferta_CreadoEn DEFAULT (SYSDATETIME()),
    ActualizadoEn DATETIME2(0)  NOT NULL CONSTRAINT DF_Oferta_ActualizadoEn DEFAULT (SYSDATETIME()),
    CONSTRAINT CK_Oferta_Json CHECK (ISJSON(Funciones) = 1 AND ISJSON(Idiomas) = 1 AND ISJSON(Documentos) = 1
                                     AND ISJSON(Beneficios) = 1 AND ISJSON(Etapas) = 1)
);
CREATE INDEX IX_Oferta_Empresa ON Bolsa.Oferta (EmpresaId);
CREATE INDEX IX_Oferta_Vigentes ON Bolsa.Oferta (FechaLimite) WHERE Activa = 1;

-- Carreras a las que va dirigida la oferta
CREATE TABLE Bolsa.OfertaCarrera (
    OfertaId  INT NOT NULL CONSTRAINT FK_OfertaCarrera_Oferta REFERENCES Bolsa.Oferta (OfertaId) ON DELETE CASCADE,
    CarreraId INT NOT NULL CONSTRAINT FK_OfertaCarrera_Carrera REFERENCES Academico.Carrera (CarreraId),
    CONSTRAINT PK_OfertaCarrera PRIMARY KEY (OfertaId, CarreraId)
);
CREATE INDEX IX_OfertaCarrera_Carrera ON Bolsa.OfertaCarrera (CarreraId);

-- Habilidades que pide la oferta
CREATE TABLE Bolsa.OfertaHabilidad (
    OfertaId    INT NOT NULL CONSTRAINT FK_OfertaHabilidad_Oferta REFERENCES Bolsa.Oferta (OfertaId) ON DELETE CASCADE,
    HabilidadId INT NOT NULL CONSTRAINT FK_OfertaHabilidad_Habilidad REFERENCES Academico.Habilidad (HabilidadId),
    CONSTRAINT PK_OfertaHabilidad PRIMARY KEY (OfertaId, HabilidadId)
);

CREATE TABLE Bolsa.Postulacion (
    PostulacionId INT IDENTITY(1,1) CONSTRAINT PK_Postulacion PRIMARY KEY,
    OfertaId      INT           NOT NULL CONSTRAINT FK_Postulacion_Oferta REFERENCES Bolsa.Oferta (OfertaId),
    EstudianteId  INT           NOT NULL CONSTRAINT FK_Postulacion_Estudiante REFERENCES Academico.Usuario (UsuarioId),
    Estado        VARCHAR(10)   NOT NULL CONSTRAINT DF_Postulacion_Estado DEFAULT ('postulado')
                  CONSTRAINT CK_Postulacion_Estado CHECK (Estado IN ('postulado', 'revision', 'entrevista', 'aceptado', 'rechazado', 'retirado')),
    Mensaje       NVARCHAR(1000) NOT NULL CONSTRAINT DF_Postulacion_Mensaje DEFAULT (N''),
    CvRuta        NVARCHAR(400) NULL,
    CreadoEn      DATETIME2(0)  NOT NULL CONSTRAINT DF_Postulacion_CreadoEn DEFAULT (SYSDATETIME()),
    ActualizadoEn DATETIME2(0)  NOT NULL CONSTRAINT DF_Postulacion_ActualizadoEn DEFAULT (SYSDATETIME()),
    CONSTRAINT UQ_Postulacion_OfertaEstudiante UNIQUE (OfertaId, EstudianteId)
);
CREATE INDEX IX_Postulacion_Estudiante ON Bolsa.Postulacion (EstudianteId);
CREATE INDEX IX_Postulacion_OfertaEstado ON Bolsa.Postulacion (OfertaId, Estado);

CREATE TABLE Bolsa.OfertaGuardada (
    EstudianteId INT NOT NULL CONSTRAINT FK_OfertaGuardada_Estudiante REFERENCES Academico.Usuario (UsuarioId) ON DELETE CASCADE,
    OfertaId     INT NOT NULL CONSTRAINT FK_OfertaGuardada_Oferta REFERENCES Bolsa.Oferta (OfertaId) ON DELETE CASCADE,
    CreadoEn     DATETIME2(0) NOT NULL CONSTRAINT DF_OfertaGuardada_CreadoEn DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_OfertaGuardada PRIMARY KEY (EstudianteId, OfertaId)
);

CREATE TABLE Bolsa.Notificacion (
    NotificacionId BIGINT IDENTITY(1,1) CONSTRAINT PK_Notificacion PRIMARY KEY,
    UsuarioId      INT           NOT NULL CONSTRAINT FK_Notificacion_Usuario REFERENCES Academico.Usuario (UsuarioId) ON DELETE CASCADE,
    ActorId        INT           NULL CONSTRAINT FK_Notificacion_Actor REFERENCES Academico.Usuario (UsuarioId),
    Tipo           VARCHAR(12)   NOT NULL CONSTRAINT CK_Notificacion_Tipo CHECK (Tipo IN ('postulacion', 'estado', 'empresa', 'conexion')),
    Titulo         NVARCHAR(200) NOT NULL,
    Cuerpo         NVARCHAR(500) NOT NULL CONSTRAINT DF_Notificacion_Cuerpo DEFAULT (N''),
    Enlace         NVARCHAR(300) NOT NULL CONSTRAINT DF_Notificacion_Enlace DEFAULT (N'/'),
    LeidaEn        DATETIME2(0)  NULL,
    CreadoEn       DATETIME2(0)  NOT NULL CONSTRAINT DF_Notificacion_CreadoEn DEFAULT (SYSDATETIME())
);
CREATE INDEX IX_Notificacion_Usuario ON Bolsa.Notificacion (UsuarioId, CreadoEn DESC);
CREATE INDEX IX_Notificacion_NoLeidas ON Bolsa.Notificacion (UsuarioId) WHERE LeidaEn IS NULL;

CREATE TABLE Bolsa.Noticia (
    NoticiaId   INT IDENTITY(1,1) CONSTRAINT PK_Noticia PRIMARY KEY,
    FechaEvento DATE          NOT NULL CONSTRAINT DF_Noticia_FechaEvento DEFAULT (CAST(SYSDATETIME() AS DATE)),
    Titulo      NVARCHAR(200) NOT NULL,
    Cuerpo      NVARCHAR(MAX) NOT NULL CONSTRAINT DF_Noticia_Cuerpo DEFAULT (N''),
    CreadoEn    DATETIME2(0)  NOT NULL CONSTRAINT DF_Noticia_CreadoEn DEFAULT (SYSDATETIME())
);
GO

/* ---------------------------------------------------------------------
   Esquema Auditoria (solo se inserta; UPDATE y DELETE los bloquean
   triggers INSTEAD OF en 04_triggers_auditoria.sql)
   UsuarioAppId = usuario del portal (SESSION_CONTEXT), UsuarioBD = login SQL
   --------------------------------------------------------------------- */
CREATE TABLE Auditoria.PostulacionHistorial (
    HistorialId    BIGINT IDENTITY(1,1) CONSTRAINT PK_PostulacionHistorial PRIMARY KEY,
    PostulacionId  INT           NOT NULL CONSTRAINT FK_PostulacionHistorial_Postulacion REFERENCES Bolsa.Postulacion (PostulacionId),
    EstadoAnterior VARCHAR(10)   NULL,
    EstadoNuevo    VARCHAR(10)   NOT NULL,
    Nota           NVARCHAR(500) NOT NULL CONSTRAINT DF_PostulacionHistorial_Nota DEFAULT (N''),
    UsuarioAppId   INT           NULL,
    UsuarioBD      SYSNAME       NOT NULL CONSTRAINT DF_PostulacionHistorial_UsuarioBD DEFAULT (ORIGINAL_LOGIN()),
    FechaHora      DATETIME2(3)  NOT NULL CONSTRAINT DF_PostulacionHistorial_FechaHora DEFAULT (SYSDATETIME())
);
CREATE INDEX IX_PostulacionHistorial_Postulacion ON Auditoria.PostulacionHistorial (PostulacionId, FechaHora);

CREATE TABLE Auditoria.EmpresaHistorial (
    HistorialId    BIGINT IDENTITY(1,1) CONSTRAINT PK_EmpresaHistorial PRIMARY KEY,
    EmpresaId      INT           NOT NULL CONSTRAINT FK_EmpresaHistorial_Empresa REFERENCES Bolsa.Empresa (EmpresaId),
    Accion         VARCHAR(10)   NOT NULL CONSTRAINT CK_EmpresaHistorial_Accion CHECK (Accion IN ('alta', 'estado', 'datos')),
    EstadoAnterior VARCHAR(10)   NULL,
    EstadoNuevo    VARCHAR(10)   NOT NULL,
    RucAnterior    CHAR(11)      NULL,
    RucNuevo       CHAR(11)      NOT NULL,
    RazonSocialAnterior NVARCHAR(200) NULL,
    RazonSocialNueva    NVARCHAR(200) NOT NULL,
    Nota           NVARCHAR(500) NULL,
    UsuarioAppId   INT           NULL,
    UsuarioBD      SYSNAME       NOT NULL CONSTRAINT DF_EmpresaHistorial_UsuarioBD DEFAULT (ORIGINAL_LOGIN()),
    FechaHora      DATETIME2(3)  NOT NULL CONSTRAINT DF_EmpresaHistorial_FechaHora DEFAULT (SYSDATETIME())
);
CREATE INDEX IX_EmpresaHistorial_Empresa ON Auditoria.EmpresaHistorial (EmpresaId, FechaHora);

CREATE TABLE Auditoria.UsuarioRolHistorial (
    HistorialId  BIGINT IDENTITY(1,1) CONSTRAINT PK_UsuarioRolHistorial PRIMARY KEY,
    UsuarioId    INT          NOT NULL CONSTRAINT FK_UsuarioRolHistorial_Usuario REFERENCES Academico.Usuario (UsuarioId),
    RolAnterior  VARCHAR(10)  NOT NULL,
    RolNuevo     VARCHAR(10)  NOT NULL,
    UsuarioAppId INT          NULL,
    UsuarioBD    SYSNAME      NOT NULL CONSTRAINT DF_UsuarioRolHistorial_UsuarioBD DEFAULT (ORIGINAL_LOGIN()),
    FechaHora    DATETIME2(3) NOT NULL CONSTRAINT DF_UsuarioRolHistorial_FechaHora DEFAULT (SYSDATETIME())
);

-- Errores capturados en los bloques CATCH (se guardan después del ROLLBACK)
CREATE TABLE Auditoria.ErrorTransaccion (
    ErrorId       BIGINT IDENTITY(1,1) CONSTRAINT PK_ErrorTransaccion PRIMARY KEY,
    Procedimiento SYSNAME        NOT NULL,
    NumeroError   INT            NOT NULL,
    Mensaje       NVARCHAR(4000) NOT NULL,
    Linea         INT            NULL,
    Parametros    NVARCHAR(1000) NULL,
    UsuarioAppId  INT            NULL,
    UsuarioBD     SYSNAME        NOT NULL CONSTRAINT DF_ErrorTransaccion_UsuarioBD DEFAULT (ORIGINAL_LOGIN()),
    FechaHora     DATETIME2(3)   NOT NULL CONSTRAINT DF_ErrorTransaccion_FechaHora DEFAULT (SYSDATETIME())
);
GO
