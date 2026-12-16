/* =====================================================================
   TalentoMDD · 04 · Triggers de auditoría e inmutabilidad (Fase 2)

   El usuario del portal que hace la operación llega en SESSION_CONTEXT:
   los procedimientos ejecutan sp_set_session_context 'UsuarioId' (y 'Nota'
   cuando hay un comentario) y los triggers lo leen.

   AFTER      → registran lo que ya pasó (historial)
   INSTEAD OF → reemplazan la operación: bloquean UPDATE/DELETE en la
                auditoría y convierten DELETE en baja lógica
   ===================================================================== */
USE TalentoMDD;
GO

/* ---------------------------------------------------------------------
   AFTER INSERT, UPDATE · Bolsa.Postulacion
   Cada postulación nueva y cada cambio de estado deja una fila en
   Auditoria.PostulacionHistorial (la línea de tiempo del estudiante).
   --------------------------------------------------------------------- */
CREATE TRIGGER Bolsa.trg_Postulacion_Historial
ON Bolsa.Postulacion
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    INSERT INTO Auditoria.PostulacionHistorial (PostulacionId, EstadoAnterior, EstadoNuevo, Nota, UsuarioAppId)
    SELECT i.PostulacionId,
           d.Estado,
           i.Estado,
           COALESCE(CAST(SESSION_CONTEXT(N'Nota') AS NVARCHAR(500)),
                    CASE WHEN d.PostulacionId IS NULL THEN N'Postulación enviada' ELSE N'' END),
           CAST(SESSION_CONTEXT(N'UsuarioId') AS INT)
    FROM inserted AS i
    LEFT JOIN deleted AS d ON d.PostulacionId = i.PostulacionId
    WHERE d.PostulacionId IS NULL          -- alta
       OR d.Estado <> i.Estado;            -- cambio de estado
END
GO

/* ---------------------------------------------------------------------
   INSTEAD OF DELETE · Bolsa.Postulacion
   Una postulación nunca se borra: si está en 'postulado' pasa a
   'retirado' (baja lógica). Si ya avanzó en el proceso, se rechaza.
   --------------------------------------------------------------------- */
CREATE TRIGGER Bolsa.trg_Postulacion_BajaLogica
ON Bolsa.Postulacion
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted WHERE Estado NOT IN ('postulado', 'retirado'))
        THROW 50020, N'Solo se puede retirar una postulación en estado «postulado». Las que avanzaron se conservan.', 1;

    UPDATE p
    SET Estado = 'retirado', ActualizadoEn = SYSDATETIME()
    FROM Bolsa.Postulacion AS p
    JOIN deleted AS d ON d.PostulacionId = p.PostulacionId
    WHERE d.Estado = 'postulado';            -- el AFTER UPDATE registra el cambio en la auditoría
END
GO

/* ---------------------------------------------------------------------
   AFTER INSERT, UPDATE · Bolsa.Empresa
   Registra el alta, cada cambio de estado (verificación) y cada cambio
   de los datos que identifican a la empresa (RUC, razón social).
   --------------------------------------------------------------------- */
CREATE TRIGGER Bolsa.trg_Empresa_Historial
ON Bolsa.Empresa
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    INSERT INTO Auditoria.EmpresaHistorial
        (EmpresaId, Accion, EstadoAnterior, EstadoNuevo, RucAnterior, RucNuevo,
         RazonSocialAnterior, RazonSocialNueva, Nota, UsuarioAppId)
    SELECT i.EmpresaId,
           CASE WHEN d.EmpresaId IS NULL THEN 'alta'
                WHEN d.Estado <> i.Estado THEN 'estado'
                ELSE 'datos' END,
           d.Estado, i.Estado, d.Ruc, i.Ruc, d.RazonSocial, i.RazonSocial,
           CAST(SESSION_CONTEXT(N'Nota') AS NVARCHAR(500)),
           CAST(SESSION_CONTEXT(N'UsuarioId') AS INT)
    FROM inserted AS i
    LEFT JOIN deleted AS d ON d.EmpresaId = i.EmpresaId
    WHERE d.EmpresaId IS NULL
       OR d.Estado <> i.Estado
       OR d.Ruc <> i.Ruc
       OR d.RazonSocial <> i.RazonSocial;
END
GO

/* ---------------------------------------------------------------------
   AFTER UPDATE · Academico.Usuario
   Cambiar el rol de alguien (p. ej. darle 'admin') siempre deja rastro.
   --------------------------------------------------------------------- */
CREATE TRIGGER Academico.trg_Usuario_CambioRol
ON Academico.Usuario
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(Rol) RETURN;

    INSERT INTO Auditoria.UsuarioRolHistorial (UsuarioId, RolAnterior, RolNuevo, UsuarioAppId)
    SELECT i.UsuarioId, d.Rol, i.Rol, CAST(SESSION_CONTEXT(N'UsuarioId') AS INT)
    FROM inserted AS i
    JOIN deleted AS d ON d.UsuarioId = i.UsuarioId
    WHERE d.Rol <> i.Rol;
END
GO

/* ---------------------------------------------------------------------
   INSTEAD OF DELETE · Bolsa.Oferta
   Una oferta que ya recibió postulaciones no se borra: se desactiva
   para no perder el historial de los estudiantes. Sin postulaciones,
   se borra de verdad (sus carreras, habilidades y guardados en cascada).
   --------------------------------------------------------------------- */
CREATE TRIGGER Bolsa.trg_Oferta_Eliminar
ON Bolsa.Oferta
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE o
    SET Activa = 0, ActualizadoEn = SYSDATETIME()
    FROM Bolsa.Oferta AS o
    JOIN deleted AS d ON d.OfertaId = o.OfertaId
    WHERE EXISTS (SELECT 1 FROM Bolsa.Postulacion AS p WHERE p.OfertaId = d.OfertaId);

    DELETE o
    FROM Bolsa.Oferta AS o
    JOIN deleted AS d ON d.OfertaId = o.OfertaId
    WHERE NOT EXISTS (SELECT 1 FROM Bolsa.Postulacion AS p WHERE p.OfertaId = d.OfertaId);
END
GO

/* ---------------------------------------------------------------------
   INSTEAD OF UPDATE, DELETE · tablas de Auditoria (inmutabilidad)
   Solo se permite INSERT. Ni dbo puede corregir o borrar un registro
   sin deshabilitar antes el trigger (y ALTER está denegado a los roles).
   --------------------------------------------------------------------- */
CREATE TRIGGER Auditoria.trg_PostulacionHistorial_Inmutable
ON Auditoria.PostulacionHistorial
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    THROW 50030, N'Auditoria.PostulacionHistorial es inmutable: solo admite INSERT.', 1;
END
GO

CREATE TRIGGER Auditoria.trg_EmpresaHistorial_Inmutable
ON Auditoria.EmpresaHistorial
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    THROW 50031, N'Auditoria.EmpresaHistorial es inmutable: solo admite INSERT.', 1;
END
GO

CREATE TRIGGER Auditoria.trg_UsuarioRolHistorial_Inmutable
ON Auditoria.UsuarioRolHistorial
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    THROW 50032, N'Auditoria.UsuarioRolHistorial es inmutable: solo admite INSERT.', 1;
END
GO

CREATE TRIGGER Auditoria.trg_ErrorTransaccion_Inmutable
ON Auditoria.ErrorTransaccion
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    THROW 50033, N'Auditoria.ErrorTransaccion es inmutable: solo admite INSERT.', 1;
END
GO
