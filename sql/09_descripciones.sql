/* =====================================================================
   TalentoMDD · 09 · Descripciones guardadas DENTRO de la base
   Cada esquema, tabla y procedimiento principal lleva su explicación
   (propiedad extendida MS_Description). En SSMS se ven con
   clic derecho sobre la tabla > Properties > Extended Properties.
   Se puede ejecutar varias veces: si la descripción existe, la actualiza.
   ===================================================================== */
USE TalentoMDD;
GO
SET NOCOUNT ON;

DECLARE @D TABLE (Esquema SYSNAME NULL, Tipo VARCHAR(10) NULL, Objeto SYSNAME NULL, Texto NVARCHAR(500) NOT NULL);

INSERT INTO @D (Esquema, Tipo, Objeto, Texto) VALUES
-- La base
(NULL, NULL, NULL, N'TalentoMDD: portal de empleabilidad que conecta a estudiantes y egresados de la UNAMAD con empresas verificadas.'),
-- Los tres esquemas
(N'Academico', NULL, NULL, N'Las PERSONAS: facultades, carreras, usuarios y sus habilidades.'),
(N'Bolsa',     NULL, NULL, N'El NEGOCIO: empresas, ofertas de trabajo o prácticas y postulaciones.'),
(N'Auditoria', NULL, NULL, N'La MEMORIA: qué cambió, quién lo hizo y cuándo. No se puede modificar ni borrar.'),
-- Academico
(N'Academico', 'TABLE', N'Facultad',         N'Facultades de la universidad.'),
(N'Academico', 'TABLE', N'Carrera',          N'Carreras profesionales. Cada una pertenece a una facultad.'),
(N'Academico', 'TABLE', N'Usuario',          N'Todas las personas del portal: estudiantes, egresados, docentes, empresas y administradores.'),
(N'Academico', 'TABLE', N'Habilidad',        N'Catálogo de habilidades, por ejemplo SQL o Excel.'),
(N'Academico', 'TABLE', N'UsuarioHabilidad', N'Tabla puente: qué habilidades tiene cada usuario.'),
(N'Academico', 'TABLE', N'Conexion',         N'Red de contactos: qué usuario sigue a qué otro.'),
-- Bolsa
(N'Bolsa', 'TABLE', N'Empresa',         N'Empresas que publican ofertas. Un administrador debe verificarlas primero.'),
(N'Bolsa', 'TABLE', N'Oferta',          N'Convocatorias de prácticas, empleo o voluntariado.'),
(N'Bolsa', 'TABLE', N'OfertaCarrera',   N'Tabla puente: a qué carreras va dirigida cada oferta.'),
(N'Bolsa', 'TABLE', N'OfertaHabilidad', N'Tabla puente: qué habilidades pide cada oferta.'),
(N'Bolsa', 'TABLE', N'Postulacion',     N'Tabla central: qué estudiante postuló a qué oferta y en qué estado va.'),
(N'Bolsa', 'TABLE', N'OfertaGuardada',  N'Ofertas que un estudiante guardó para verlas después.'),
(N'Bolsa', 'TABLE', N'Notificacion',    N'Avisos que recibe cada usuario.'),
(N'Bolsa', 'TABLE', N'Noticia',         N'Noticias y eventos del portal.'),
-- Auditoria
(N'Auditoria', 'TABLE', N'PostulacionHistorial', N'Historial de cada cambio de estado de una postulación.'),
(N'Auditoria', 'TABLE', N'EmpresaHistorial',     N'Historial de altas, verificaciones y cambios de datos de las empresas.'),
(N'Auditoria', 'TABLE', N'UsuarioRolHistorial',  N'Historial de los cambios de rol de los usuarios.'),
(N'Auditoria', 'TABLE', N'ErrorTransaccion',     N'Operaciones que fallaron y terminaron en ROLLBACK.'),
-- Procedimientos
(N'Academico', 'PROCEDURE', N'usp_IniciarSesion',        N'Comprueba el correo y la contraseña. Tras 5 fallos en 5 minutos bloquea el intento.'),
(N'Bolsa', 'PROCEDURE', N'usp_Postular',                 N'Operación crítica 1: un estudiante postula a una oferta. Revisa 11 reglas.'),
(N'Bolsa', 'PROCEDURE', N'usp_CambiarEstadoPostulacion', N'Operación crítica 2: la empresa avanza, acepta o rechaza una postulación.'),
(N'Bolsa', 'PROCEDURE', N'usp_VerificarEmpresa',         N'Operación crítica 3: el administrador verifica o rechaza una empresa.'),
(N'Bolsa', 'PROCEDURE', N'usp_RetirarPostulacion',       N'El estudiante retira su postulación. La fila no se borra.');

DECLARE @Esquema SYSNAME, @Tipo VARCHAR(10), @Objeto SYSNAME, @Texto NVARCHAR(500), @Nivel0 VARCHAR(10);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT Esquema, Tipo, Objeto, Texto FROM @D;
OPEN c;
FETCH NEXT FROM c INTO @Esquema, @Tipo, @Objeto, @Texto;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Nivel0 = IIF(@Esquema IS NULL, NULL, 'SCHEMA');
    IF EXISTS (SELECT 1 FROM sys.fn_listextendedproperty(N'MS_Description', @Nivel0, @Esquema, @Tipo, @Objeto, NULL, NULL))
        EXEC sys.sp_updateextendedproperty N'MS_Description', @Texto, @Nivel0, @Esquema, @Tipo, @Objeto;
    ELSE
        EXEC sys.sp_addextendedproperty N'MS_Description', @Texto, @Nivel0, @Esquema, @Tipo, @Objeto;
    FETCH NEXT FROM c INTO @Esquema, @Tipo, @Objeto, @Texto;
END;
CLOSE c;
DEALLOCATE c;
PRINT N'Descripciones guardadas en la base.';
GO
