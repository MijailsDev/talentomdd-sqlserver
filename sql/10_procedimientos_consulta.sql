/* =====================================================================
   TalentoMDD · 10 · Consultas para la interfaz

   Los roles estudiante y empresa no pueden leer las tablas con datos
   sensibles. Estos procedimientos les muestran SOLO lo suyo:
     usp_MisPostulaciones      → las postulaciones de un estudiante
     usp_MisNotificaciones     → los avisos de un usuario
     usp_PostulantesDeEmpresa  → quienes postularon a las ofertas de
                                 la empresa que administra ese usuario
   Se puede ejecutar varias veces.
   ===================================================================== */
USE TalentoMDD;
GO

CREATE OR ALTER PROCEDURE Bolsa.usp_MisPostulaciones
    @EstudianteId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.PostulacionId, p.OfertaId, o.Titulo, e.NombreCorto AS Empresa, p.Estado, p.CreadoEn
    FROM Bolsa.Postulacion AS p
    JOIN Bolsa.Oferta  AS o ON o.OfertaId  = p.OfertaId
    JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
    WHERE p.EstudianteId = @EstudianteId
    ORDER BY p.ActualizadoEn DESC, p.PostulacionId DESC;

    -- La línea de tiempo sale de la auditoría
    SELECT h.PostulacionId, h.EstadoNuevo, h.Nota, h.FechaHora
    FROM Auditoria.PostulacionHistorial AS h
    JOIN Bolsa.Postulacion AS p ON p.PostulacionId = h.PostulacionId
    WHERE p.EstudianteId = @EstudianteId
    ORDER BY h.FechaHora, h.HistorialId;
END
GO

CREATE OR ALTER PROCEDURE Bolsa.usp_MisNotificaciones
    @UsuarioId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP (10) Titulo, Cuerpo, CreadoEn
    FROM Bolsa.Notificacion
    WHERE UsuarioId = @UsuarioId
    ORDER BY CreadoEn DESC, NotificacionId DESC;
END
GO

CREATE OR ALTER PROCEDURE Bolsa.usp_PostulantesDeEmpresa
    @ActorId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT NombreCorto AS Empresa, Estado, NotaRevision, PracticantesHistoricos
    FROM Bolsa.Empresa
    WHERE PropietarioId = @ActorId;

    SELECT o.OfertaId, o.Titulo, o.Vacantes, o.Activa, o.FechaLimite,
           (SELECT COUNT(*) FROM Bolsa.Postulacion AS x
            WHERE x.OfertaId = o.OfertaId AND x.Estado = 'aceptado') AS Aceptados
    FROM Bolsa.Oferta  AS o
    JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
    WHERE e.PropietarioId = @ActorId
    ORDER BY o.Activa DESC, o.FechaLimite DESC, o.OfertaId;

    SELECT p.PostulacionId, p.OfertaId, p.Estado, p.CreadoEn,
           CONCAT(u.Nombres, N' ', u.Apellidos) AS Postulante, c.Nombre AS Carrera, u.Ciclo, u.Rol
    FROM Bolsa.Postulacion AS p
    JOIN Bolsa.Oferta      AS o ON o.OfertaId  = p.OfertaId
    JOIN Bolsa.Empresa     AS e ON e.EmpresaId = o.EmpresaId
    JOIN Academico.Usuario AS u ON u.UsuarioId = p.EstudianteId
    LEFT JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
    WHERE e.PropietarioId = @ActorId
    ORDER BY CASE p.Estado WHEN 'entrevista' THEN 1 WHEN 'revision' THEN 2 WHEN 'postulado' THEN 3
                           WHEN 'aceptado' THEN 4 ELSE 5 END, p.CreadoEn, p.PostulacionId;
END
GO

-- Cada consulta es solo para el rol que la necesita
DENY EXECUTE ON Bolsa.usp_MisPostulaciones     TO rol_docente, rol_empresa;
DENY EXECUTE ON Bolsa.usp_PostulantesDeEmpresa TO rol_docente, rol_estudiante;
GO
