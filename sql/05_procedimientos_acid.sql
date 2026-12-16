/* =====================================================================
   TalentoMDD · 05 · Operaciones críticas transaccionales (Fase 2)

   Patrón de todos los procedimientos:
     SET XACT_ABORT ON   → cualquier error deja la transacción no confirmable
     BEGIN TRY
        BEGIN TRANSACTION
          validaciones de negocio → THROW 50xxx (fuerza el CATCH)
          escrituras en varias tablas (todas o ninguna: atomicidad)
        COMMIT
     END TRY
     BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK
        registrar el error en Auditoria.ErrorTransaccion (después del ROLLBACK
        para que el registro no se deshaga)
        THROW (la aplicación recibe el mensaje original)
     END CATCH

   Concurrencia: las filas que deciden la operación se leen con
   WITH (UPDLOCK, HOLDLOCK) para que dos transacciones no acepten al
   mismo tiempo la última vacante (aislamiento).
   ===================================================================== */
USE TalentoMDD;
GO

/* ---------------------------------------------------------------------
   Utilidades
   --------------------------------------------------------------------- */
-- Dígito verificador del RUC (SUNAT, módulo 11)
CREATE FUNCTION Bolsa.fn_RucDigitoVerificador (@Base CHAR(10))
RETURNS CHAR(1)
WITH SCHEMABINDING
AS
BEGIN
    DECLARE @Suma INT =
          CAST(SUBSTRING(@Base, 1, 1) AS INT) * 5 + CAST(SUBSTRING(@Base, 2, 1) AS INT) * 4
        + CAST(SUBSTRING(@Base, 3, 1) AS INT) * 3 + CAST(SUBSTRING(@Base, 4, 1) AS INT) * 2
        + CAST(SUBSTRING(@Base, 5, 1) AS INT) * 7 + CAST(SUBSTRING(@Base, 6, 1) AS INT) * 6
        + CAST(SUBSTRING(@Base, 7, 1) AS INT) * 5 + CAST(SUBSTRING(@Base, 8, 1) AS INT) * 4
        + CAST(SUBSTRING(@Base, 9, 1) AS INT) * 3 + CAST(SUBSTRING(@Base, 10, 1) AS INT) * 2;
    DECLARE @Digito INT = 11 - (@Suma % 11);
    RETURN CAST(CASE WHEN @Digito = 10 THEN 0 WHEN @Digito = 11 THEN 1 ELSE @Digito END AS CHAR(1));
END
GO

-- RUC válido: 11 dígitos, prefijo de contribuyente (10, 15, 16, 17, 20) y dígito verificador correcto
CREATE FUNCTION Bolsa.fn_RucValido (@Ruc CHAR(11))
RETURNS BIT
WITH SCHEMABINDING
AS
BEGIN
    IF @Ruc IS NULL OR @Ruc LIKE '%[^0-9]%' OR LEN(@Ruc) <> 11 RETURN 0;
    IF LEFT(@Ruc, 2) NOT IN ('10', '15', '16', '17', '20') RETURN 0;
    RETURN CASE WHEN RIGHT(@Ruc, 1) = Bolsa.fn_RucDigitoVerificador(LEFT(@Ruc, 10)) THEN 1 ELSE 0 END;
END
GO

-- Guarda el error del bloque CATCH. Debe llamarse dentro del CATCH y después del ROLLBACK.
CREATE PROCEDURE Auditoria.usp_RegistrarError
    @Procedimiento SYSNAME,
    @Parametros    NVARCHAR(1000) = NULL,
    @UsuarioAppId  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO Auditoria.ErrorTransaccion (Procedimiento, NumeroError, Mensaje, Linea, Parametros, UsuarioAppId)
    VALUES (@Procedimiento, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), @Parametros, @UsuarioAppId);
END
GO

/* =====================================================================
   OPERACIÓN 1 · Postular a una oferta (estudiante / egresado)
   Tablas que cambian juntas:
     Bolsa.Postulacion (INSERT)
     Auditoria.PostulacionHistorial (INSERT, por trigger)
     Bolsa.Notificacion (INSERT, aviso a la empresa)
   ===================================================================== */
CREATE PROCEDURE Bolsa.usp_Postular
    @EstudianteId  INT,
    @OfertaId      INT,
    @Mensaje       NVARCHAR(1000) = N'',
    @PostulacionId INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Rol VARCHAR(10), @Activo BIT, @Ciclo TINYINT, @CarreraId INT, @CvRuta NVARCHAR(400), @NombreEstudiante NVARCHAR(170);
    DECLARE @Titulo NVARCHAR(200), @OfertaActiva BIT, @FechaLimite DATE, @SoloEgresados BIT, @CicloMinimo TINYINT,
            @Vacantes INT, @EstadoEmpresa VARCHAR(10), @PropietarioId INT, @Msg NVARCHAR(400);

    BEGIN TRY
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = @EstudianteId;

        BEGIN TRANSACTION;

        -- 1. El postulante
        SELECT @Rol = Rol, @Activo = Activo, @Ciclo = Ciclo, @CarreraId = CarreraId, @CvRuta = CvRuta,
               @NombreEstudiante = CONCAT(Nombres, N' ', Apellidos)
        FROM Academico.Usuario
        WHERE UsuarioId = @EstudianteId;

        IF @Rol IS NULL OR @Activo = 0
            THROW 50101, N'El usuario no existe o su cuenta está inactiva.', 1;
        IF @Rol NOT IN ('estudiante', 'egresado')
            THROW 50102, N'Solo estudiantes y egresados pueden postular.', 1;
        IF @CvRuta IS NULL
            THROW 50103, N'Sube tu CV en PDF antes de postular.', 1;

        -- 2. La oferta, bloqueada hasta el COMMIT (nadie la cierra ni cubre la vacante mientras tanto)
        SELECT @Titulo = o.Titulo, @OfertaActiva = o.Activa, @FechaLimite = o.FechaLimite,
               @SoloEgresados = o.SoloEgresados, @CicloMinimo = o.CicloMinimo, @Vacantes = o.Vacantes,
               @EstadoEmpresa = e.Estado, @PropietarioId = e.PropietarioId
        FROM Bolsa.Oferta AS o WITH (UPDLOCK, HOLDLOCK)
        JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
        WHERE o.OfertaId = @OfertaId;

        IF @Titulo IS NULL
            THROW 50104, N'La oferta no existe.', 1;
        IF @OfertaActiva = 0 OR @EstadoEmpresa <> 'verificada'
            THROW 50105, N'La oferta no está disponible (pausada o de una empresa no verificada).', 1;
        IF @FechaLimite < CAST(SYSDATETIME() AS DATE)
            THROW 50106, N'La convocatoria ya cerró.', 1;
        IF @SoloEgresados = 1 AND @Rol <> 'egresado'
            THROW 50107, N'Esta oferta es solo para egresados.', 1;
        IF @Rol = 'estudiante' AND @CicloMinimo IS NOT NULL AND ISNULL(@Ciclo, 0) < @CicloMinimo
        BEGIN
            SET @Msg = CONCAT(N'La oferta pide estar al menos en el ciclo ', @CicloMinimo, N'.');
            THROW 50108, @Msg, 1;
        END
        IF EXISTS (SELECT 1 FROM Bolsa.OfertaCarrera WHERE OfertaId = @OfertaId)
           AND NOT EXISTS (SELECT 1 FROM Bolsa.OfertaCarrera WHERE OfertaId = @OfertaId AND CarreraId = @CarreraId)
            THROW 50109, N'La oferta no está dirigida a tu carrera.', 1;
        IF (SELECT COUNT(*) FROM Bolsa.Postulacion WHERE OfertaId = @OfertaId AND Estado = 'aceptado') >= @Vacantes
            THROW 50110, N'Las vacantes de esta oferta ya están cubiertas.', 1;
        IF EXISTS (SELECT 1 FROM Bolsa.Postulacion WHERE OfertaId = @OfertaId AND EstudianteId = @EstudianteId)
            THROW 50111, N'Ya postulaste a esta oferta.', 1;

        -- 3. Escrituras (todas o ninguna)
        INSERT INTO Bolsa.Postulacion (OfertaId, EstudianteId, Mensaje, CvRuta)
        VALUES (@OfertaId, @EstudianteId, ISNULL(@Mensaje, N''), @CvRuta);
        SET @PostulacionId = SCOPE_IDENTITY();
        -- trg_Postulacion_Historial escribe Auditoria.PostulacionHistorial

        IF @PropietarioId IS NOT NULL
            INSERT INTO Bolsa.Notificacion (UsuarioId, ActorId, Tipo, Titulo, Cuerpo, Enlace)
            VALUES (@PropietarioId, @EstudianteId, 'postulacion',
                    CONCAT(N'Nueva postulación: ', @Titulo),
                    CONCAT(@NombreEstudiante, N' postuló a tu oferta.'),
                    CONCAT(N'/empresa/ofertas/', @OfertaId, N'/postulantes'));

        COMMIT TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @Params NVARCHAR(1000) = CONCAT(N'@EstudianteId=', @EstudianteId, N', @OfertaId=', @OfertaId);
        EXEC Auditoria.usp_RegistrarError @Procedimiento = N'Bolsa.usp_Postular', @Parametros = @Params, @UsuarioAppId = @EstudianteId;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
        THROW;
    END CATCH
END
GO

/* =====================================================================
   OPERACIÓN 2 · Cambiar el estado de una postulación (empresa / admin)
   Flujo: postulado → revision → entrevista → aceptado
          (rechazado se permite desde cualquier estado abierto)
   Tablas que cambian juntas:
     Bolsa.Postulacion (UPDATE de la postulación y, si se llenan las
                        vacantes, rechazo automático de las demás)
     Auditoria.PostulacionHistorial (INSERT por cada cambio, por trigger)
     Bolsa.Notificacion (INSERT, aviso a cada estudiante afectado)
     Bolsa.Oferta (UPDATE Activa = 0 al cubrir la última vacante)
     Bolsa.Empresa (UPDATE PracticantesHistoricos + 1 al aceptar)
   ===================================================================== */
CREATE PROCEDURE Bolsa.usp_CambiarEstadoPostulacion
    @ActorId       INT,
    @PostulacionId INT,
    @NuevoEstado   VARCHAR(10),
    @Nota          NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @RolActor VARCHAR(10), @OfertaId INT, @EstudianteId INT, @EstadoActual VARCHAR(10),
            @EmpresaId INT, @PropietarioId INT, @EstadoEmpresa VARCHAR(10), @Vacantes INT,
            @Titulo NVARCHAR(200), @NombreEmpresa NVARCHAR(80), @Aceptados INT;

    BEGIN TRY
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = @ActorId;
        EXEC sys.sp_set_session_context @key = N'Nota', @value = @Nota;

        IF @NuevoEstado NOT IN ('revision', 'entrevista', 'aceptado', 'rechazado')
            THROW 50201, N'Estado no válido. Usa: revision, entrevista, aceptado o rechazado.', 1;

        BEGIN TRANSACTION;

        SELECT @RolActor = Rol FROM Academico.Usuario WHERE UsuarioId = @ActorId AND Activo = 1;

        -- Postulación y oferta bloqueadas hasta el COMMIT
        SELECT @OfertaId = p.OfertaId, @EstudianteId = p.EstudianteId, @EstadoActual = p.Estado
        FROM Bolsa.Postulacion AS p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.PostulacionId = @PostulacionId;

        IF @OfertaId IS NULL
            THROW 50202, N'La postulación no existe.', 1;

        SELECT @EmpresaId = o.EmpresaId, @Vacantes = o.Vacantes, @Titulo = o.Titulo,
               @PropietarioId = e.PropietarioId, @EstadoEmpresa = e.Estado, @NombreEmpresa = e.NombreCorto
        FROM Bolsa.Oferta AS o WITH (UPDLOCK, HOLDLOCK)
        JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
        WHERE o.OfertaId = @OfertaId;

        -- Quién puede: el dueño de la empresa de la oferta o un admin
        IF @RolActor IS NULL OR NOT (@RolActor = 'admin' OR (@RolActor = 'empresa' AND @PropietarioId = @ActorId))
            THROW 50203, N'Solo la empresa dueña de la oferta o un administrador pueden cambiar esta postulación.', 1;
        IF @EstadoEmpresa <> 'verificada' AND @RolActor <> 'admin'
            THROW 50204, N'La empresa no está verificada.', 1;

        -- Reglas de transición
        IF @EstadoActual IN ('aceptado', 'rechazado', 'retirado')
            THROW 50205, N'La postulación ya está cerrada y no puede cambiar.', 1;
        IF @NuevoEstado <> 'rechazado'
           AND CASE @NuevoEstado WHEN 'revision' THEN 2 WHEN 'entrevista' THEN 3 WHEN 'aceptado' THEN 4 END
            <= CASE @EstadoActual WHEN 'postulado' THEN 1 WHEN 'revision' THEN 2 WHEN 'entrevista' THEN 3 END
            THROW 50206, N'El proceso no puede retroceder ni repetir un estado.', 1;
        IF @NuevoEstado = 'aceptado' AND @EstadoActual <> 'entrevista'
            THROW 50207, N'Solo se acepta a quien pasó por la entrevista.', 1;
        IF @NuevoEstado = 'rechazado' AND NULLIF(LTRIM(RTRIM(@Nota)), N'') IS NULL
            THROW 50208, N'Indica el motivo del rechazo.', 1;

        IF @NuevoEstado = 'aceptado'
        BEGIN
            SELECT @Aceptados = COUNT(*) FROM Bolsa.Postulacion WHERE OfertaId = @OfertaId AND Estado = 'aceptado';
            IF @Aceptados >= @Vacantes
                THROW 50209, N'Las vacantes de esta oferta ya están cubiertas.', 1;
        END

        -- Escrituras
        UPDATE Bolsa.Postulacion
        SET Estado = @NuevoEstado, ActualizadoEn = SYSDATETIME()
        WHERE PostulacionId = @PostulacionId;              -- trigger → Auditoria.PostulacionHistorial

        INSERT INTO Bolsa.Notificacion (UsuarioId, ActorId, Tipo, Titulo, Cuerpo, Enlace)
        VALUES (@EstudianteId, @ActorId, 'estado',
                CASE @NuevoEstado WHEN 'revision'   THEN N'Tu postulación está en revisión'
                                  WHEN 'entrevista' THEN N'¡Te invitan a una entrevista!'
                                  WHEN 'aceptado'   THEN N'¡Fuiste aceptado/a!'
                                  ELSE N'Actualización de tu postulación' END,
                CONCAT(@Titulo, N' · ', @NombreEmpresa), N'/postulaciones');

        IF @NuevoEstado = 'aceptado'
        BEGIN
            UPDATE Bolsa.Empresa
            SET PracticantesHistoricos = PracticantesHistoricos + 1, ActualizadoEn = SYSDATETIME()
            WHERE EmpresaId = @EmpresaId;

            -- ¿Se cubrió la última vacante? Cerrar la oferta y rechazar a los que siguen en proceso
            IF @Aceptados + 1 = @Vacantes
            BEGIN
                UPDATE Bolsa.Oferta SET Activa = 0, ActualizadoEn = SYSDATETIME() WHERE OfertaId = @OfertaId;

                EXEC sys.sp_set_session_context @key = N'Nota', @value = N'Vacantes cubiertas: convocatoria cerrada.';

                DECLARE @Cerradas TABLE (EstudianteId INT);
                UPDATE Bolsa.Postulacion
                SET Estado = 'rechazado', ActualizadoEn = SYSDATETIME()
                OUTPUT inserted.EstudianteId INTO @Cerradas
                WHERE OfertaId = @OfertaId AND Estado IN ('postulado', 'revision', 'entrevista');

                INSERT INTO Bolsa.Notificacion (UsuarioId, ActorId, Tipo, Titulo, Cuerpo, Enlace)
                SELECT EstudianteId, @ActorId, 'estado', N'Actualización de tu postulación',
                       CONCAT(@Titulo, N' · ', @NombreEmpresa, N': las vacantes ya se cubrieron. ¡Sigue postulando!'),
                       N'/postulaciones'
                FROM @Cerradas;
            END
        END

        COMMIT TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
        EXEC sys.sp_set_session_context @key = N'Nota', @value = NULL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @Params NVARCHAR(1000) = CONCAT(N'@ActorId=', @ActorId, N', @PostulacionId=', @PostulacionId, N', @NuevoEstado=', @NuevoEstado);
        EXEC Auditoria.usp_RegistrarError @Procedimiento = N'Bolsa.usp_CambiarEstadoPostulacion', @Parametros = @Params, @UsuarioAppId = @ActorId;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
        EXEC sys.sp_set_session_context @key = N'Nota', @value = NULL;
        THROW;
    END CATCH
END
GO

/* =====================================================================
   OPERACIÓN 3 · Verificar o rechazar una empresa (administrador)
   Tablas que cambian juntas:
     Bolsa.Empresa (UPDATE Estado y NotaRevision)
     Auditoria.EmpresaHistorial (INSERT, por trigger)
     Bolsa.Oferta (UPDATE Activa = 0 de todas sus ofertas si se rechaza)
     Bolsa.Notificacion (INSERT, aviso al representante)
   ===================================================================== */
CREATE PROCEDURE Bolsa.usp_VerificarEmpresa
    @AdminId     INT,
    @EmpresaId   INT,
    @NuevoEstado VARCHAR(10),
    @Nota        NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @RolActor VARCHAR(10), @EstadoActual VARCHAR(10), @Ruc CHAR(11), @PropietarioId INT, @Nombre NVARCHAR(80);

    BEGIN TRY
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = @AdminId;
        EXEC sys.sp_set_session_context @key = N'Nota', @value = @Nota;

        IF @NuevoEstado NOT IN ('verificada', 'rechazada')
            THROW 50301, N'Estado no válido. Usa: verificada o rechazada.', 1;

        BEGIN TRANSACTION;

        SELECT @RolActor = Rol FROM Academico.Usuario WHERE UsuarioId = @AdminId AND Activo = 1;
        IF @RolActor IS NULL OR @RolActor <> 'admin'
            THROW 50302, N'Solo un administrador de la Oficina de Empleabilidad puede verificar empresas.', 1;

        SELECT @EstadoActual = Estado, @Ruc = Ruc, @PropietarioId = PropietarioId, @Nombre = NombreCorto
        FROM Bolsa.Empresa WITH (UPDLOCK, HOLDLOCK)
        WHERE EmpresaId = @EmpresaId;

        IF @EstadoActual IS NULL
            THROW 50303, N'La empresa no existe.', 1;
        IF @EstadoActual = @NuevoEstado
            THROW 50304, N'La empresa ya tiene ese estado.', 1;
        IF @NuevoEstado = 'verificada' AND Bolsa.fn_RucValido(@Ruc) = 0
            THROW 50305, N'No se puede verificar: el RUC no es válido (prefijo o dígito verificador).', 1;
        IF @NuevoEstado = 'rechazada' AND NULLIF(LTRIM(RTRIM(@Nota)), N'') IS NULL
            THROW 50306, N'Indica el motivo del rechazo para que la empresa pueda corregirlo.', 1;

        UPDATE Bolsa.Empresa
        SET Estado = @NuevoEstado, NotaRevision = @Nota, ActualizadoEn = SYSDATETIME()
        WHERE EmpresaId = @EmpresaId;                      -- trigger → Auditoria.EmpresaHistorial

        IF @NuevoEstado = 'rechazada'
            UPDATE Bolsa.Oferta SET Activa = 0, ActualizadoEn = SYSDATETIME()
            WHERE EmpresaId = @EmpresaId AND Activa = 1;

        IF @PropietarioId IS NOT NULL
            INSERT INTO Bolsa.Notificacion (UsuarioId, ActorId, Tipo, Titulo, Cuerpo, Enlace)
            VALUES (@PropietarioId, @AdminId, 'empresa',
                    CASE @NuevoEstado WHEN 'verificada' THEN N'¡Tu empresa fue verificada!'
                                      ELSE N'La verificación de tu empresa fue rechazada' END,
                    CASE @NuevoEstado WHEN 'verificada' THEN N'Ya puedes publicar ofertas.'
                                      ELSE @Nota END,
                    N'/empresa');

        COMMIT TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
        EXEC sys.sp_set_session_context @key = N'Nota', @value = NULL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @Params NVARCHAR(1000) = CONCAT(N'@AdminId=', @AdminId, N', @EmpresaId=', @EmpresaId, N', @NuevoEstado=', @NuevoEstado);
        EXEC Auditoria.usp_RegistrarError @Procedimiento = N'Bolsa.usp_VerificarEmpresa', @Parametros = @Params, @UsuarioAppId = @AdminId;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
        EXEC sys.sp_set_session_context @key = N'Nota', @value = NULL;
        THROW;
    END CATCH
END
GO

/* ---------------------------------------------------------------------
   Retirar una postulación (estudiante). El DELETE lo convierte en
   'retirado' el trigger INSTEAD OF DELETE.
   --------------------------------------------------------------------- */
CREATE PROCEDURE Bolsa.usp_RetirarPostulacion
    @EstudianteId  INT,
    @PostulacionId INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = @EstudianteId;
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM Bolsa.Postulacion WITH (UPDLOCK, HOLDLOCK)
                       WHERE PostulacionId = @PostulacionId AND EstudianteId = @EstudianteId)
            THROW 50401, N'La postulación no existe o no es tuya.', 1;

        DELETE FROM Bolsa.Postulacion WHERE PostulacionId = @PostulacionId;   -- INSTEAD OF → 'retirado'

        COMMIT TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @Params NVARCHAR(1000) = CONCAT(N'@EstudianteId=', @EstudianteId, N', @PostulacionId=', @PostulacionId);
        EXEC Auditoria.usp_RegistrarError @Procedimiento = N'Bolsa.usp_RetirarPostulacion', @Parametros = @Params, @UsuarioAppId = @EstudianteId;
        EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
        THROW;
    END CATCH
END
GO

/* ---------------------------------------------------------------------
   DENY EXECUTE por procedimiento (complementa 03_seguridad_roles.sql)
   --------------------------------------------------------------------- */
DENY EXECUTE ON Bolsa.usp_Postular                  TO rol_docente, rol_empresa;
DENY EXECUTE ON Bolsa.usp_RetirarPostulacion        TO rol_docente, rol_empresa;
DENY EXECUTE ON Bolsa.usp_CambiarEstadoPostulacion  TO rol_estudiante, rol_docente;
DENY EXECUTE ON Bolsa.usp_VerificarEmpresa          TO rol_estudiante, rol_docente, rol_empresa;
GO
