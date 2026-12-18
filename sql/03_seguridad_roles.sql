/* =====================================================================
   TalentoMDD · 03 · Gobernanza: vistas seguras, roles y permisos (Fase 1)

   La seguridad se resuelve con:
     1) Vistas que exponen solo columnas y filas no sensibles.
     2) Roles de base de datos con GRANT mínimo.
     3) DENY explícito sobre la información sensible: un DENY siempre gana
        a cualquier GRANT, aunque el usuario reciba otro rol más adelante.
     4) Las escrituras se hacen solo por procedimientos almacenados
        (05_procedimientos_acid.sql). Como procedimientos, vistas y tablas
        son de dbo, el encadenamiento de propiedad permite que el
        procedimiento escriba aunque el rol tenga DENY sobre la tabla.
   ===================================================================== */
USE TalentoMDD;
GO

/* ---------------------------------------------------------------------
   Vistas públicas (sin columnas sensibles)
   --------------------------------------------------------------------- */
CREATE VIEW Academico.vDirectorio
AS
SELECT u.UsuarioId, u.Rol, u.Nombres, u.Apellidos, u.Correo, u.CarreraId, c.Nombre AS Carrera,
       u.Ciclo, u.AnioEgreso, u.Titular, u.Ubicacion, u.FotoUrl
FROM Academico.Usuario AS u
LEFT JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
WHERE u.Activo = 1 AND u.Rol IN ('estudiante', 'egresado', 'docente');
GO

CREATE VIEW Bolsa.vEmpresaPublica
AS
SELECT EmpresaId, Slug, Nombre, NombreCorto, Sector, Descripcion, Direccion, Distrito,
       Latitud, Longitud, Telefono, Correo, SitioWeb, RepNombre, RepCargo,
       AnioAlianza, PracticantesHistoricos, LogoUrl, PortadaUrl, Galeria
FROM Bolsa.Empresa
WHERE Estado = 'verificada';
GO

CREATE VIEW Bolsa.vOfertaPublica
AS
SELECT o.OfertaId, o.EmpresaId, e.NombreCorto AS Empresa, o.Tipo, o.Titulo, o.Modalidad, o.Lugar,
       o.CicloMinimo, o.SoloEgresados, o.Pago, o.Remunerada, o.Vacantes, o.FechaLimite,
       o.Descripcion, o.Horario, o.Duracion, o.Destacada, o.CreadoEn
FROM Bolsa.Oferta AS o
JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
WHERE o.Activa = 1 AND e.Estado = 'verificada' AND o.FechaLimite >= CAST(SYSDATETIME() AS DATE);
GO

/* ---------------------------------------------------------------------
   Roles
   --------------------------------------------------------------------- */
CREATE ROLE rol_estudiante;   -- estudiantes y egresados: postulan
CREATE ROLE rol_docente;      -- docentes: solo comunidad y consulta
CREATE ROLE rol_empresa;      -- empresas: publican ofertas y evalúan postulantes
CREATE ROLE rol_admin;        -- Oficina de Empleabilidad: verifica empresas y gestiona catálogos
CREATE ROLE rol_auditor;      -- control interno: solo lectura del rastro de auditoría
GO

/* ---------------------------------------------------------------------
   GRANT: lo mínimo que cada rol necesita
   --------------------------------------------------------------------- */
-- Catálogos y vistas públicas: todos los roles de la aplicación
GRANT SELECT ON Academico.Facultad      TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Academico.Carrera       TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Academico.Habilidad     TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Bolsa.vEmpresaPublica   TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Bolsa.vOfertaPublica    TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Bolsa.OfertaCarrera     TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Bolsa.OfertaHabilidad   TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Bolsa.Noticia           TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;
GRANT SELECT ON Academico.vDirectorio   TO rol_estudiante, rol_docente;

-- Operaciones de negocio: solo por procedimientos almacenados
GRANT EXECUTE ON SCHEMA::Bolsa TO rol_estudiante, rol_docente, rol_empresa;

-- Administrador: gestiona los esquemas de negocio y lee la auditoría
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::Academico TO rol_admin;
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::Bolsa     TO rol_admin;
GRANT SELECT ON SCHEMA::Auditoria TO rol_admin;

-- Auditor: lee la auditoría y las tablas que necesita para cruzarla
GRANT SELECT ON SCHEMA::Auditoria   TO rol_auditor;
GRANT SELECT ON Bolsa.Postulacion   TO rol_auditor;
GRANT SELECT ON Bolsa.Oferta        TO rol_auditor;
GO

/* ---------------------------------------------------------------------
   DENY explícitos sobre información sensible
   --------------------------------------------------------------------- */
-- 1) Credenciales: nadie lee ni cambia el hash de la contraseña, ni el admin
DENY SELECT, UPDATE ON Academico.Usuario (ClaveHash) TO rol_estudiante, rol_docente, rol_empresa, rol_admin, rol_auditor;

-- 2) Datos personales de contacto y CV: solo se exponen por procedimientos con filtro
DENY SELECT ON Academico.Usuario (Telefono, CvRuta, CodigoEstudiante) TO rol_estudiante, rol_docente, rol_empresa, rol_auditor;

-- 3) Nadie se cambia a sí mismo el rol, el correo ni el estado de la cuenta (lo hace el admin)
DENY UPDATE ON Academico.Usuario (Rol, Correo, Activo) TO rol_estudiante, rol_docente, rol_empresa;

-- 4) Datos tributarios y de contacto privado de las empresas
DENY SELECT ON Bolsa.Empresa (Ruc, RepCorreo, RepTelefono, NotaRevision) TO rol_estudiante, rol_docente;

-- 5) Una empresa no puede autoverificarse ni destacar sus propias ofertas
DENY UPDATE ON Bolsa.Empresa (Estado, NotaRevision, PropietarioId, PracticantesHistoricos) TO rol_empresa;
DENY UPDATE ON Bolsa.Oferta (Destacada) TO rol_empresa;

-- 6) Las postulaciones solo se crean y cambian por procedimiento (con sus reglas y su auditoría)
DENY INSERT, UPDATE, DELETE ON Bolsa.Postulacion TO rol_estudiante, rol_docente, rol_empresa;
DENY SELECT ON Bolsa.Postulacion TO rol_docente;

-- 7) Esquema de auditoría: los roles de la aplicación no lo leen
DENY SELECT, INSERT, UPDATE, DELETE ON SCHEMA::Auditoria TO rol_estudiante, rol_docente, rol_empresa;

-- 8) Inmutabilidad: ni el admin ni el auditor escriben en la auditoría ni la alteran
--    (ALTER denegado = no pueden deshabilitar sus triggers)
DENY INSERT, UPDATE, DELETE, ALTER ON SCHEMA::Auditoria TO rol_admin, rol_auditor;

-- 9) El auditor es de solo lectura: no ejecuta operaciones ni modifica datos
DENY INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::Academico TO rol_auditor;
DENY INSERT, UPDATE, DELETE, EXECUTE ON SCHEMA::Bolsa     TO rol_auditor;
GO
-- Los DENY EXECUTE por procedimiento (p. ej. docente y empresa no postulan)
-- están al final de 05_procedimientos_acid.sql, después de crear los procedimientos.

/* ---------------------------------------------------------------------
   Usuarios de demostración (sin login) para probar los permisos con
   EXECUTE AS USER en 08_pruebas.sql
   --------------------------------------------------------------------- */
CREATE USER demo_estudiante WITHOUT LOGIN;
CREATE USER demo_docente    WITHOUT LOGIN;
CREATE USER demo_empresa    WITHOUT LOGIN;
CREATE USER demo_admin      WITHOUT LOGIN;
CREATE USER demo_auditor    WITHOUT LOGIN;

ALTER ROLE rol_estudiante ADD MEMBER demo_estudiante;
ALTER ROLE rol_docente    ADD MEMBER demo_docente;
ALTER ROLE rol_empresa    ADD MEMBER demo_empresa;
ALTER ROLE rol_admin      ADD MEMBER demo_admin;
ALTER ROLE rol_auditor    ADD MEMBER demo_auditor;
GO

/* ---------------------------------------------------------------------
   Inicio de sesión
   Antes de identificarse, la aplicación usa rol_acceso: un rol técnico
   que no lee ninguna tabla y solo puede ejecutar los dos procedimientos
   de abajo. La contraseña se compara dentro de la base y nunca sale.
   --------------------------------------------------------------------- */
-- Hash con sal: 16 bytes al azar + SHA-256. Dos contraseñas iguales dan resultados distintos.
CREATE FUNCTION Academico.fn_ClaveHash (@Clave NVARCHAR(128), @Sal VARBINARY(16))
RETURNS VARBINARY(64)
AS
BEGIN
    RETURN @Sal + HASHBYTES('SHA2_256', @Sal + CAST(@Clave AS VARBINARY(256)));
END
GO

-- Datos de la cuenta que la interfaz necesita para saludar y orientar (sin datos sensibles)
CREATE PROCEDURE Academico.usp_MiCuenta
    @UsuarioId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT u.UsuarioId, u.Rol, CONCAT(u.Nombres, N' ', u.Apellidos) AS Nombre, c.Nombre AS Carrera, u.Ciclo,
           IIF(u.CvRuta IS NULL, 0, 1) AS TieneCv
    FROM Academico.Usuario AS u
    LEFT JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
    WHERE u.UsuarioId = @UsuarioId AND u.Activo = 1;
END
GO

-- El mensaje es el mismo si falla el correo o la contraseña: así no se sabe qué correos existen
CREATE PROCEDURE Academico.usp_IniciarSesion
    @Correo NVARCHAR(254),
    @Clave  NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @UsuarioId INT, @ClaveHash VARBINARY(64), @Parametros NVARCHAR(1000) = CONCAT(N'Correo=', @Correo);

    BEGIN TRY
        IF (SELECT COUNT(*) FROM Auditoria.ErrorTransaccion
            WHERE Procedimiento = N'Academico.usp_IniciarSesion' AND NumeroError = 50401
              AND Parametros = @Parametros AND FechaHora > DATEADD(MINUTE, -5, SYSDATETIME())) >= 5
            THROW 50402, N'Demasiados intentos fallidos. Espera 5 minutos.', 1;

        SELECT @UsuarioId = UsuarioId, @ClaveHash = ClaveHash
        FROM Academico.Usuario
        WHERE Correo = @Correo AND Activo = 1;

        IF @ClaveHash IS NULL OR @Clave IS NULL
           OR @ClaveHash <> Academico.fn_ClaveHash(@Clave, CAST(SUBSTRING(@ClaveHash, 1, 16) AS VARBINARY(16)))
            THROW 50401, N'El correo o la contraseña no son correctos.', 1;
    END TRY
    BEGIN CATCH
        -- Se anota el correo del intento, nunca la contraseña
        IF ERROR_NUMBER() = 50401
            EXEC Auditoria.usp_RegistrarError N'Academico.usp_IniciarSesion', @Parametros;
        THROW;
    END CATCH;

    EXEC Academico.usp_MiCuenta @UsuarioId;
END
GO

CREATE ROLE rol_acceso;       -- rol técnico: solo sirve para identificarse
CREATE USER demo_acceso WITHOUT LOGIN;
ALTER ROLE rol_acceso ADD MEMBER demo_acceso;
GRANT EXECUTE ON Academico.usp_IniciarSesion TO rol_acceso;
GRANT EXECUTE ON Academico.usp_MiCuenta      TO rol_acceso;
GO
