/* =====================================================================
   TalentoMDD · 08 · Pruebas de las reglas de negocio, triggers y DENY

   Cada prueba guarda su resultado en #R. Al final se muestra la tabla y,
   si alguna falla, el script termina con error (ejecutar.ps1 lo detecta).
   Las pruebas modifican los datos de prueba: vuelve a correr
   .\scripts\ejecutar.ps1 para empezar de cero.
   ===================================================================== */
USE TalentoMDD;
GO
SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#R') IS NOT NULL DROP TABLE #R;
CREATE TABLE #R (Id INT IDENTITY, Grupo NVARCHAR(40), Prueba NVARCHAR(200), Esperado NVARCHAR(100), Obtenido NVARCHAR(400), OK BIT);

DECLARE @e INT, @m NVARCHAR(4000), @n INT, @x INT, @y INT, @Id INT;

/* ---------------------------------------------------------------------
   Datos que usan las pruebas
   --------------------------------------------------------------------- */
DECLARE @Admin INT   = (SELECT UsuarioId FROM Academico.Usuario WHERE Rol = 'admin');
DECLARE @Docente INT = (SELECT UsuarioId FROM Academico.Usuario WHERE Rol = 'docente');
DECLARE @Lucia INT   = (SELECT UsuarioId FROM Academico.Usuario WHERE Correo = N'rrhh@amazoniacodelab-prueba.pe');
DECLARE @Jorge INT   = (SELECT UsuarioId FROM Academico.Usuario WHERE Correo = N'gerencia@castanastambopata-prueba.pe');
DECLARE @Patricia INT = (SELECT UsuarioId FROM Academico.Usuario WHERE Correo = N'admin@contadoresmdd-prueba.pe');

DECLARE @Sis INT  = (SELECT CarreraId FROM Academico.Carrera WHERE Codigo = 'sis');
DECLARE @Agro INT = (SELECT CarreraId FROM Academico.Carrera WHERE Codigo = 'agro');
DECLARE @Ecot INT = (SELECT CarreraId FROM Academico.Carrera WHERE Codigo = 'ecot');

DECLARE @OfSoporte INT   = (SELECT OfertaId FROM Bolsa.Oferta WHERE Titulo = N'Practicante de soporte y redes');      -- abierta, sis, ciclo 5, 2 vacantes
DECLARE @OfWeb INT       = (SELECT OfertaId FROM Bolsa.Oferta WHERE Titulo = N'Practicante de desarrollo web');       -- ya cerró
DECLARE @OfSig INT       = (SELECT OfertaId FROM Bolsa.Oferta WHERE Titulo = N'Especialista SIG');                    -- solo egresados
DECLARE @OfMarketing INT = (SELECT OfertaId FROM Bolsa.Oferta WHERE Titulo = N'Practicante de marketing digital');    -- abierta, ecot/sis, ciclo 6

DECLARE @EmpAmazonia INT  = (SELECT EmpresaId FROM Bolsa.Empresa WHERE Slug = 'amazonia-code-lab');
DECLARE @EmpForestal INT  = (SELECT EmpresaId FROM Bolsa.Empresa WHERE Slug = 'forestal-manu');
DECLARE @EmpContadores INT = (SELECT EmpresaId FROM Bolsa.Empresa WHERE Slug = 'contadores-mdd');
DECLARE @EmpSelva INT     = (SELECT EmpresaId FROM Bolsa.Empresa WHERE Slug = 'selva-digital');

-- Estudiantes nuevos solo para las pruebas (así no dependen de los datos generados)
INSERT INTO Academico.Usuario (Rol, Nombres, Apellidos, Correo, CodigoEstudiante, CarreraId, Ciclo, CvRuta, CvNombre)
VALUES ('estudiante', N'Prueba', N'Sistemas Uno',    N'99990001@unamad.edu.pe', '99990001', @Sis,  7, N'cvs/99990001/cv.pdf', N'CV.pdf'),
       ('estudiante', N'Prueba', N'Sistemas Dos',    N'99990002@unamad.edu.pe', '99990002', @Sis,  8, N'cvs/99990002/cv.pdf', N'CV.pdf'),
       ('estudiante', N'Prueba', N'Sistemas Tres',   N'99990003@unamad.edu.pe', '99990003', @Sis,  6, N'cvs/99990003/cv.pdf', N'CV.pdf'),
       ('estudiante', N'Prueba', N'Ecoturismo Uno',  N'99990004@unamad.edu.pe', '99990004', @Ecot, 7, N'cvs/99990004/cv.pdf', N'CV.pdf'),
       ('estudiante', N'Prueba', N'Ecoturismo Dos',  N'99990005@unamad.edu.pe', '99990005', @Ecot, 9, N'cvs/99990005/cv.pdf', N'CV.pdf');
DECLARE @E1 INT = (SELECT UsuarioId FROM Academico.Usuario WHERE CodigoEstudiante = '99990001');
DECLARE @E2 INT = (SELECT UsuarioId FROM Academico.Usuario WHERE CodigoEstudiante = '99990002');
DECLARE @E3 INT = (SELECT UsuarioId FROM Academico.Usuario WHERE CodigoEstudiante = '99990003');
DECLARE @EstMkt INT    = (SELECT UsuarioId FROM Academico.Usuario WHERE CodigoEstudiante = '99990004');
DECLARE @EstRetira INT = (SELECT UsuarioId FROM Academico.Usuario WHERE CodigoEstudiante = '99990005');

DECLARE @SinCv INT    = (SELECT TOP 1 UsuarioId FROM Academico.Usuario WHERE Rol = 'estudiante' AND CvRuta IS NULL);
DECLARE @EstSis INT   = (SELECT TOP 1 UsuarioId FROM Academico.Usuario WHERE Rol = 'estudiante' AND CarreraId = @Sis AND CvRuta IS NOT NULL);
DECLARE @EstAgro INT  = (SELECT TOP 1 UsuarioId FROM Academico.Usuario WHERE Rol = 'estudiante' AND CarreraId = @Agro AND Ciclo >= 5 AND CvRuta IS NOT NULL);

INSERT INTO #R VALUES (N'Datos', N'Hay datos suficientes para las pruebas', N'sí',
    CASE WHEN @SinCv IS NULL OR @EstAgro IS NULL OR @EstSis IS NULL THEN N'faltan estudiantes en los datos de prueba' ELSE N'sí' END,
    CASE WHEN @SinCv IS NULL OR @EstAgro IS NULL OR @EstSis IS NULL THEN 0 ELSE 1 END);

DECLARE @PostAntes INT = (SELECT COUNT(*) FROM Bolsa.Postulacion);
DECLARE @ErroresAntes INT = (SELECT COUNT(*) FROM Auditoria.ErrorTransaccion);

/* =====================================================================
   OPERACIÓN 1 · usp_Postular
   ===================================================================== */
-- Caso exitoso
SET @Id = NULL; SET @n = (SELECT COUNT(*) FROM Bolsa.Notificacion WHERE UsuarioId = @Lucia);
BEGIN TRY
    EXEC Bolsa.usp_Postular @EstudianteId = @E1, @OfertaId = @OfSoporte, @Mensaje = N'Quiero aprender redes.', @PostulacionId = @Id OUTPUT;
    SET @m = N'ok';
END TRY BEGIN CATCH SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'1 · Postular', N'Postulación válida: crea la postulación', N'estado postulado',
    ISNULL((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @Id), @m),
    IIF((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @Id) = 'postulado', 1, 0));
INSERT INTO #R VALUES (N'1 · Postular', N'… y el trigger AFTER registra el historial con el usuario', N'1 fila, usuario = estudiante',
    CONCAT((SELECT COUNT(*) FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @Id), N' fila(s), usuario = ',
           (SELECT MAX(UsuarioAppId) FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @Id)),
    IIF((SELECT COUNT(*) FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @Id AND UsuarioAppId = @E1) = 1, 1, 0));
INSERT INTO #R VALUES (N'1 · Postular', N'… y avisa a la empresa', N'+1 notificación',
    CONCAT(N'+', (SELECT COUNT(*) FROM Bolsa.Notificacion WHERE UsuarioId = @Lucia) - @n),
    IIF((SELECT COUNT(*) FROM Bolsa.Notificacion WHERE UsuarioId = @Lucia) - @n = 1, 1, 0));

-- Casos que deben terminar en ROLLBACK (número de error esperado)
DECLARE @Casos TABLE (Prueba NVARCHAR(200), Estudiante INT, Oferta INT, Esperado INT);
INSERT INTO @Casos VALUES
    (N'Postular dos veces a la misma oferta',             @E1,      @OfSoporte, 50111),
    (N'Postular sin CV',                                  @SinCv,   @OfSoporte, 50103),
    (N'Postular a una convocatoria vencida',              @EstSis,  @OfWeb,     50106),
    (N'Estudiante (no egresado) a oferta solo egresados', @E2,      @OfSig,     50107),
    (N'Oferta no dirigida a su carrera',                  @EstAgro, @OfSoporte, 50109),
    (N'Un docente intenta postular',                      @Docente, @OfSoporte, 50102),
    (N'Oferta que no existe',                             @E2,      -1,         50104);

DECLARE @Prueba NVARCHAR(200), @Est INT, @Of INT, @Esp INT;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Prueba, Estudiante, Oferta, Esperado FROM @Casos;
OPEN c; FETCH NEXT FROM c INTO @Prueba, @Est, @Of, @Esp;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @e = NULL; SET @m = NULL;
    BEGIN TRY EXEC Bolsa.usp_Postular @EstudianteId = @Est, @OfertaId = @Of; END TRY
    BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
    INSERT INTO #R VALUES (N'1 · Postular', @Prueba, CONCAT(N'ROLLBACK ', @Esp),
                           IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = @Esp, 1, 0));
    FETCH NEXT FROM c INTO @Prueba, @Est, @Of, @Esp;
END
CLOSE c; DEALLOCATE c;

INSERT INTO #R VALUES (N'1 · Postular', N'Atomicidad: los intentos fallidos no dejaron filas', N'+1 postulación (solo la válida)',
    CONCAT(N'+', (SELECT COUNT(*) FROM Bolsa.Postulacion) - @PostAntes),
    IIF((SELECT COUNT(*) FROM Bolsa.Postulacion) - @PostAntes = 1, 1, 0));
INSERT INTO #R VALUES (N'1 · Postular', N'Cada ROLLBACK quedó en Auditoria.ErrorTransaccion', N'+7 errores',
    CONCAT(N'+', (SELECT COUNT(*) FROM Auditoria.ErrorTransaccion) - @ErroresAntes),
    IIF((SELECT COUNT(*) FROM Auditoria.ErrorTransaccion) - @ErroresAntes = 7, 1, 0));

/* =====================================================================
   OPERACIÓN 2 · usp_CambiarEstadoPostulacion
   ===================================================================== */
DECLARE @P1 INT = @Id, @P2 INT, @P3 INT;
EXEC Bolsa.usp_Postular @EstudianteId = @E2, @OfertaId = @OfSoporte, @PostulacionId = @P2 OUTPUT;
EXEC Bolsa.usp_Postular @EstudianteId = @E3, @OfertaId = @OfSoporte, @PostulacionId = @P3 OUTPUT;

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Jorge, @PostulacionId = @P1, @NuevoEstado = 'revision'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Una empresa ajena cambia la postulación', N'ROLLBACK 50203', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50203, 1, 0));

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P1, @NuevoEstado = 'aceptado'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Aceptar sin pasar por la entrevista', N'ROLLBACK 50207', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50207, 1, 0));

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P2, @NuevoEstado = 'rechazado'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Rechazar sin indicar el motivo', N'ROLLBACK 50208', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50208, 1, 0));

-- Flujo completo de P1: revision → entrevista → aceptado
SET @x = (SELECT PracticantesHistoricos FROM Bolsa.Empresa WHERE EmpresaId = @EmpAmazonia);
SET @m = N'ok';
BEGIN TRY
    EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P1, @NuevoEstado = 'revision';
    EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P1, @NuevoEstado = 'entrevista', @Nota = N'Entrevista el lunes 9:00';
    EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P1, @NuevoEstado = 'aceptado';
END TRY BEGIN CATCH SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Flujo completo hasta aceptado', N'aceptado y 4 eventos en el historial',
    CONCAT((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @P1), N', ',
           (SELECT COUNT(*) FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @P1), N' eventos', IIF(@m = N'ok', N'', N' · ' + @m)),
    IIF((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @P1) = 'aceptado'
        AND (SELECT COUNT(*) FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @P1) = 4, 1, 0));
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'La nota de la entrevista llegó al historial (SESSION_CONTEXT)', N'Entrevista el lunes 9:00',
    ISNULL((SELECT TOP 1 Nota FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @P1 AND EstadoNuevo = 'entrevista'), N'(nada)'),
    IIF(EXISTS (SELECT 1 FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @P1 AND Nota = N'Entrevista el lunes 9:00'), 1, 0));
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Aceptar suma un practicante a la empresa', N'+1',
    CONCAT(N'+', (SELECT PracticantesHistoricos FROM Bolsa.Empresa WHERE EmpresaId = @EmpAmazonia) - @x),
    IIF((SELECT PracticantesHistoricos FROM Bolsa.Empresa WHERE EmpresaId = @EmpAmazonia) - @x = 1, 1, 0));

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P1, @NuevoEstado = 'revision'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Cambiar una postulación ya cerrada', N'ROLLBACK 50205', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50205, 1, 0));

-- P2 cubre la segunda (y última) vacante: la oferta se cierra y P3 se rechaza sola
EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P2, @NuevoEstado = 'entrevista';
EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Lucia, @PostulacionId = @P2, @NuevoEstado = 'aceptado';
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Última vacante cubierta: la oferta se cierra', N'Activa = 0',
    CONCAT(N'Activa = ', (SELECT CAST(Activa AS INT) FROM Bolsa.Oferta WHERE OfertaId = @OfSoporte)),
    IIF((SELECT Activa FROM Bolsa.Oferta WHERE OfertaId = @OfSoporte) = 0, 1, 0));
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'… y los demás postulantes pasan a rechazado con motivo', N'rechazado · Vacantes cubiertas…',
    CONCAT((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @P3), N' · ',
           (SELECT TOP 1 Nota FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @P3 ORDER BY HistorialId DESC)),
    IIF((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @P3) = 'rechazado', 1, 0));

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_Postular @EstudianteId = @EstSis, @OfertaId = @OfSoporte; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'2 · Cambiar estado', N'Postular a la oferta ya cerrada', N'ROLLBACK 50105', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50105, 1, 0));

/* =====================================================================
   OPERACIÓN 3 · usp_VerificarEmpresa
   ===================================================================== */
SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_VerificarEmpresa @AdminId = @Lucia, @EmpresaId = @EmpContadores, @NuevoEstado = 'verificada'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'3 · Verificar empresa', N'Un usuario empresa intenta verificar', N'ROLLBACK 50302', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50302, 1, 0));

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_VerificarEmpresa @AdminId = @Admin, @EmpresaId = @EmpSelva, @NuevoEstado = 'verificada'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'3 · Verificar empresa', N'Verificar una empresa con RUC inválido', N'ROLLBACK 50305 y sigue pendiente',
    CONCAT(IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), N' · ', (SELECT Estado FROM Bolsa.Empresa WHERE EmpresaId = @EmpSelva)),
    IIF(@e = 50305 AND (SELECT Estado FROM Bolsa.Empresa WHERE EmpresaId = @EmpSelva) = 'pendiente', 1, 0));

SET @e = NULL;
BEGIN TRY EXEC Bolsa.usp_VerificarEmpresa @AdminId = @Admin, @EmpresaId = @EmpSelva, @NuevoEstado = 'rechazada'; END TRY
BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'3 · Verificar empresa', N'Rechazar sin indicar el motivo', N'ROLLBACK 50306', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50306, 1, 0));

SET @n = (SELECT COUNT(*) FROM Bolsa.Notificacion WHERE UsuarioId = @Patricia);
EXEC Bolsa.usp_VerificarEmpresa @AdminId = @Admin, @EmpresaId = @EmpContadores, @NuevoEstado = 'verificada';
INSERT INTO #R VALUES (N'3 · Verificar empresa', N'Verificación válida: estado, auditoría con el admin y aviso', N'verificada · auditoría · +1 aviso',
    CONCAT((SELECT Estado FROM Bolsa.Empresa WHERE EmpresaId = @EmpContadores), N' · usuario auditado ',
           (SELECT TOP 1 UsuarioAppId FROM Auditoria.EmpresaHistorial WHERE EmpresaId = @EmpContadores AND Accion = 'estado' ORDER BY HistorialId DESC),
           N' · +', (SELECT COUNT(*) FROM Bolsa.Notificacion WHERE UsuarioId = @Patricia) - @n),
    IIF((SELECT Estado FROM Bolsa.Empresa WHERE EmpresaId = @EmpContadores) = 'verificada'
        AND EXISTS (SELECT 1 FROM Auditoria.EmpresaHistorial WHERE EmpresaId = @EmpContadores AND Accion = 'estado' AND UsuarioAppId = @Admin)
        AND (SELECT COUNT(*) FROM Bolsa.Notificacion WHERE UsuarioId = @Patricia) - @n = 1, 1, 0));

-- Rechazar una empresa verificada desactiva sus ofertas (se deshace al final para no alterar los datos)
BEGIN TRANSACTION;
    EXEC Bolsa.usp_VerificarEmpresa @AdminId = @Admin, @EmpresaId = @EmpForestal, @NuevoEstado = 'rechazada', @Nota = N'Convenio vencido';
    SET @x = (SELECT COUNT(*) FROM Bolsa.Oferta WHERE EmpresaId = @EmpForestal AND Activa = 1);
ROLLBACK TRANSACTION;
INSERT INTO #R VALUES (N'3 · Verificar empresa', N'Rechazar una empresa desactiva todas sus ofertas', N'0 ofertas activas',
    CONCAT(@x, N' ofertas activas'), IIF(@x = 0, 1, 0));

/* =====================================================================
   TRIGGERS · inmutabilidad y bajas lógicas
   ===================================================================== */
SET @e = NULL;
BEGIN TRY UPDATE Auditoria.PostulacionHistorial SET Nota = N'alterado' WHERE PostulacionId = @P1; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'Triggers', N'UPDATE sobre la auditoría (incluso como dbo)', N'INSTEAD OF → 50030', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50030, 1, 0));

SET @e = NULL;
BEGIN TRY DELETE FROM Auditoria.EmpresaHistorial WHERE EmpresaId = @EmpContadores; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'Triggers', N'DELETE sobre la auditoría', N'INSTEAD OF → 50031', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50031, 1, 0));

SET @e = NULL;
BEGIN TRY DELETE FROM Bolsa.Postulacion WHERE PostulacionId = @P1; END TRY
BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH;
INSERT INTO #R VALUES (N'Triggers', N'Borrar una postulación aceptada', N'INSTEAD OF → 50020', IIF(@e IS NULL, N'no falló', CONCAT(@e, N': ', @m)), IIF(@e = 50020, 1, 0));

SET @Id = NULL;
EXEC Bolsa.usp_Postular @EstudianteId = @EstRetira, @OfertaId = @OfMarketing, @PostulacionId = @Id OUTPUT;
EXEC Bolsa.usp_RetirarPostulacion @EstudianteId = @EstRetira, @PostulacionId = @Id;
INSERT INTO #R VALUES (N'Triggers', N'Retirar una postulación: DELETE convertido en baja lógica', N'la fila sigue, estado retirado',
    ISNULL((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @Id), N'la fila se borró'),
    IIF((SELECT Estado FROM Bolsa.Postulacion WHERE PostulacionId = @Id) = 'retirado'
        AND EXISTS (SELECT 1 FROM Auditoria.PostulacionHistorial WHERE PostulacionId = @Id AND EstadoNuevo = 'retirado'), 1, 0));

DELETE FROM Bolsa.Oferta WHERE OfertaId = @OfWeb;
INSERT INTO #R VALUES (N'Triggers', N'Borrar una oferta con postulaciones: se desactiva', N'la fila sigue, Activa = 0',
    ISNULL(CONCAT(N'Activa = ', (SELECT CAST(Activa AS INT) FROM Bolsa.Oferta WHERE OfertaId = @OfWeb)), N'la fila se borró'),
    IIF((SELECT Activa FROM Bolsa.Oferta WHERE OfertaId = @OfWeb) = 0, 1, 0));

EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = @Admin;
UPDATE Academico.Usuario SET Rol = 'egresado', Ciclo = NULL WHERE UsuarioId = @E3;
EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;
INSERT INTO #R VALUES (N'Triggers', N'Cambiar el rol de un usuario deja rastro', N'estudiante → egresado, por el admin',
    ISNULL((SELECT TOP 1 CONCAT(RolAnterior, N' → ', RolNuevo, N', por ', UsuarioAppId) FROM Auditoria.UsuarioRolHistorial WHERE UsuarioId = @E3), N'sin rastro'),
    IIF(EXISTS (SELECT 1 FROM Auditoria.UsuarioRolHistorial WHERE UsuarioId = @E3 AND RolNuevo = 'egresado' AND UsuarioAppId = @Admin), 1, 0));

/* =====================================================================
   PERMISOS · cada rol prueba sus GRANT y sus DENY con EXECUTE AS USER
   ===================================================================== */
-- Estudiante
SET @e = NULL; EXECUTE AS USER = 'demo_estudiante';
BEGIN TRY SELECT TOP 1 @m = Ruc FROM Bolsa.Empresa; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Estudiante lee el RUC de una empresa', N'DENY (229/230)', IIF(@e IS NULL, N'lo leyó', CONCAT(@e, N': ', @m)), IIF(@e IN (229, 230), 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_estudiante';
BEGIN TRY SELECT @n = COUNT(*) FROM Bolsa.vOfertaPublica; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Estudiante lee las ofertas públicas', N'permitido', IIF(@e IS NULL, CONCAT(@n, N' ofertas'), CONCAT(@e, N': ', @m)), IIF(@e IS NULL, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_estudiante';
BEGIN TRY INSERT INTO Bolsa.Postulacion (OfertaId, EstudianteId) VALUES (@OfMarketing, @EstMkt); END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Estudiante inserta una postulación saltándose el procedimiento', N'DENY (229)', IIF(@e IS NULL, N'lo insertó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

SET @e = NULL; SET @Id = NULL; EXECUTE AS USER = 'demo_estudiante';
BEGIN TRY EXEC Bolsa.usp_Postular @EstudianteId = @EstMkt, @OfertaId = @OfMarketing, @PostulacionId = @Id OUTPUT; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Estudiante postula por el procedimiento (encadenamiento de propiedad)', N'permitido',
    IIF(@e IS NULL, CONCAT(N'postulación ', @Id), CONCAT(@e, N': ', @m)), IIF(@e IS NULL AND @Id IS NOT NULL, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_estudiante';
BEGIN TRY SELECT TOP 1 @n = HistorialId FROM Auditoria.PostulacionHistorial; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Estudiante lee la auditoría', N'DENY (229)', IIF(@e IS NULL, N'la leyó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_estudiante';
BEGIN TRY UPDATE Academico.Usuario SET Rol = 'admin' WHERE 1 = 0; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Estudiante se asigna el rol de admin', N'DENY (229/230)', IIF(@e IS NULL, N'lo cambió', CONCAT(@e, N': ', @m)), IIF(@e IN (229, 230), 1, 0));

-- Docente
SET @e = NULL; EXECUTE AS USER = 'demo_docente';
BEGIN TRY EXEC Bolsa.usp_Postular @EstudianteId = @Docente, @OfertaId = @OfMarketing; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Docente ejecuta usp_Postular', N'DENY EXECUTE (229)', IIF(@e IS NULL, N'lo ejecutó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_docente';
BEGIN TRY SELECT @n = COUNT(*) FROM Bolsa.Postulacion; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Docente lee las postulaciones', N'DENY (229)', IIF(@e IS NULL, N'las leyó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

-- Empresa
SET @e = NULL; EXECUTE AS USER = 'demo_empresa';
BEGIN TRY UPDATE Bolsa.Empresa SET Estado = 'verificada' WHERE 1 = 0; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Empresa se autoverifica con UPDATE', N'DENY (229/230)', IIF(@e IS NULL, N'lo cambió', CONCAT(@e, N': ', @m)), IIF(@e IN (229, 230), 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_empresa';
BEGIN TRY EXEC Bolsa.usp_VerificarEmpresa @AdminId = @Admin, @EmpresaId = @EmpSelva, @NuevoEstado = 'rechazada', @Nota = N'x'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Empresa ejecuta usp_VerificarEmpresa (aunque pase el id del admin)', N'DENY EXECUTE (229)', IIF(@e IS NULL, N'lo ejecutó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_empresa';
BEGIN TRY UPDATE Bolsa.Oferta SET Destacada = 1 WHERE 1 = 0; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Empresa destaca su oferta en portada', N'DENY (229/230)', IIF(@e IS NULL, N'lo cambió', CONCAT(@e, N': ', @m)), IIF(@e IN (229, 230), 1, 0));

-- Admin
SET @e = NULL; EXECUTE AS USER = 'demo_admin';
BEGIN TRY SELECT TOP 1 @m = CONVERT(NVARCHAR(200), ClaveHash, 2) FROM Academico.Usuario; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Admin lee el hash de las contraseñas', N'DENY columna (230)', IIF(@e IS NULL, N'lo leyó', CONCAT(@e, N': ', @m)), IIF(@e = 230, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_admin';
BEGIN TRY SELECT @n = COUNT(*) FROM Auditoria.EmpresaHistorial; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Admin lee la auditoría', N'permitido', IIF(@e IS NULL, CONCAT(@n, N' filas'), CONCAT(@e, N': ', @m)), IIF(@e IS NULL, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_admin';
BEGIN TRY DELETE FROM Auditoria.ErrorTransaccion; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Admin borra errores de la auditoría', N'DENY (229)', IIF(@e IS NULL, N'los borró', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_admin';
BEGIN TRY ALTER TABLE Auditoria.ErrorTransaccion DISABLE TRIGGER trg_ErrorTransaccion_Inmutable; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Admin deshabilita el trigger de inmutabilidad', N'DENY ALTER (error)', IIF(@e IS NULL, N'lo deshabilitó', CONCAT(@e, N': ', @m)), IIF(@e IS NOT NULL, 1, 0));

-- Auditor
SET @e = NULL; EXECUTE AS USER = 'demo_auditor';
BEGIN TRY SELECT @n = COUNT(*) FROM Auditoria.PostulacionHistorial; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Auditor lee la auditoría', N'permitido', IIF(@e IS NULL, CONCAT(@n, N' filas'), CONCAT(@e, N': ', @m)), IIF(@e IS NULL, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_auditor';
BEGIN TRY EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @Admin, @PostulacionId = @P1, @NuevoEstado = 'revision'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Permisos', N'Auditor ejecuta una operación', N'DENY EXECUTE (229)', IIF(@e IS NULL, N'la ejecutó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

/* ---------------------------------------------------------------------
   Inicio de sesión (con el rol técnico demo_acceso)
   --------------------------------------------------------------------- */
DECLARE @Cuenta TABLE (UsuarioId INT, Rol VARCHAR(10), Nombre NVARCHAR(170), Carrera NVARCHAR(150), Ciclo TINYINT, TieneCv BIT);

SET @e = NULL; EXECUTE AS USER = 'demo_acceso';
BEGIN TRY INSERT INTO @Cuenta EXEC Academico.usp_IniciarSesion N'rquispe.prueba@unamad.edu.pe', N'demo-docente'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Inicio de sesión', N'Correo y contraseña correctos', N'devuelve la cuenta', IIF(@e IS NULL, (SELECT Nombre FROM @Cuenta), CONCAT(@e, N': ', @m)), IIF((SELECT UsuarioId FROM @Cuenta) = @Docente, 1, 0));

SET @n = (SELECT COUNT(*) FROM Auditoria.ErrorTransaccion WHERE NumeroError = 50401);
SET @e = NULL; EXECUTE AS USER = 'demo_acceso';
BEGIN TRY EXEC Academico.usp_IniciarSesion N'rquispe.prueba@unamad.edu.pe', N'DEMO-docente'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
SET @x = (SELECT COUNT(*) FROM Auditoria.ErrorTransaccion WHERE NumeroError = 50401) - @n;
INSERT INTO #R VALUES (N'Inicio de sesión', N'Contraseña incorrecta (distingue mayúsculas)', N'50401 y queda en la auditoría', CONCAT(@e, N' · anotados: ', @x), IIF(@e = 50401 AND @x = 1, 1, 0));

SET @n = 1; EXECUTE AS USER = 'demo_acceso';
WHILE @n <= 6
BEGIN
    SET @e = NULL;
    BEGIN TRY EXEC Academico.usp_IniciarSesion N'nadie@unamad.edu.pe', N'x'; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); END CATCH;
    IF @n = 5 SET @x = @e;
    SET @n += 1;
END;
REVERT;
INSERT INTO #R VALUES (N'Inicio de sesión', N'Sexto intento fallido en 5 minutos', N'50402 (bloqueado)', CONCAT(N'quinto: ', @x, N' · sexto: ', @e), IIF(@x = 50401 AND @e = 50402, 1, 0));

SET @e = NULL; EXECUTE AS USER = 'demo_acceso';
BEGIN TRY SELECT @n = COUNT(*) FROM Academico.Usuario; END TRY BEGIN CATCH SET @e = ERROR_NUMBER(); SET @m = ERROR_MESSAGE(); END CATCH; REVERT;
INSERT INTO #R VALUES (N'Inicio de sesión', N'El rol de acceso lee la tabla de usuarios', N'sin permiso (229)', IIF(@e IS NULL, N'la leyó', CONCAT(@e, N': ', @m)), IIF(@e = 229, 1, 0));

SET @x = (SELECT COUNT(ClaveHash) FROM Academico.Usuario);
SET @y = (SELECT COUNT(DISTINCT SUBSTRING(ClaveHash, 1, 16)) FROM Academico.Usuario);
INSERT INTO #R VALUES (N'Inicio de sesión', N'Cada contraseña tiene su propia sal', N'tantas sales como claves', CONCAT(@y, N' de ', @x), IIF(@x = @y, 1, 0));

/* ---------------------------------------------------------------------
   Resultado
   --------------------------------------------------------------------- */
SELECT Id, Grupo, IIF(OK = 1, 'OK', 'FALLA') AS Resultado, Prueba, Esperado, Obtenido FROM #R ORDER BY Id;

DECLARE @Total INT = (SELECT COUNT(*) FROM #R), @Fallas INT = (SELECT COUNT(*) FROM #R WHERE OK = 0);
PRINT CONCAT(N'Pruebas: ', @Total, N' · correctas: ', @Total - @Fallas, N' · fallidas: ', @Fallas);
IF @Fallas > 0 THROW 50999, N'Hay pruebas fallidas.', 1;
GO
