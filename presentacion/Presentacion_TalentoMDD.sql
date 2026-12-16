/* ╔══════════════════════════════════════════════════════════════════════╗
   ║                                                                      ║
   ║                        T A L E N T O   M D D                         ║
   ║          Base de datos de un portal de empleo universitario          ║
   ║                                                                      ║
   ╠══════════════════════════════════════════════════════════════════════╣
   ║  Curso    : Base de Datos · Segunda unidad                           ║
   ║  Docente  : Dr. Jaffet Sillo Sosa                                    ║
   ║  Grupo    : Siesquen Ttito, Jose Antony                              ║
   ║             Quispe Quispe, Mijail                                    ║
   ║             Mamani Espinoza, Josue Fidel                             ║
   ╚══════════════════════════════════════════════════════════════════════╝

   ¿DE QUÉ TRATA NUESTRO PROYECTO?
   ───────────────────────────────
   Un estudiante busca prácticas. Una empresa busca practicantes.
   TalentoMDD los conecta:

      EMPRESA  ──publica──►  OFERTA  ◄──postula──  ESTUDIANTE
         ▲                      │
         │                      ▼
      el ADMIN               cada paso queda guardado
      la verifica            en la AUDITORÍA

   ¿CÓMO USAR ESTE ARCHIVO?
   ────────────────────────
   Selecciona con el mouse UN PASO (de un título al siguiente) y pulsa F5.
   También se puede ejecutar completo: no borra ni cambia los datos del
   portal. Solo el paso 5 anota un intento fallido en la auditoría.        */

USE TalentoMDD;
GO
SET NOCOUNT ON;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 1 · FASE 1 · LOS 3 ESQUEMAS                                    ║
   ╚══════════════════════════════════════════════════════════════════════╝
   Un esquema es como una CARPETA que agrupa tablas del mismo tema:

      Academico  →  las personas   (usuarios, carreras, habilidades)
      Bolsa      →  el negocio     (empresas, ofertas, postulaciones)
      Auditoria  →  la memoria     (quién cambió qué y cuándo)

   ¿Para qué separarlas? Para dar permisos por área y tener orden.
   Las explicaciones que salen aquí están guardadas en la misma base.     */

SELECT  s.name   AS Esquema,
        t.name   AS Tabla,
        d.value  AS [Para qué sirve]
FROM        sys.tables               AS t
JOIN        sys.schemas              AS s ON s.schema_id = t.schema_id
LEFT JOIN   sys.extended_properties  AS d ON d.major_id  = t.object_id
                                         AND d.minor_id  = 0
                                         AND d.class     = 1
                                         AND d.name      = N'MS_Description'
ORDER BY s.name, t.name;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 2 · FASE 1 · LOS ROLES Y SUS PROHIBICIONES (DENY)              ║
   ╚══════════════════════════════════════════════════════════════════════╝
   GRANT = "sí puedes".     DENY = "prohibido".
   Si un usuario tiene los dos sobre lo mismo, normalmente gana el DENY.

   Tenemos 5 roles: estudiante, docente, empresa, admin y auditor.
   Esta consulta muestra qué tiene PROHIBIDO cada uno.                    */

SELECT  r.name AS Rol,
        o.Objeto AS [Sobre qué],
        STRING_AGG(CONCAT(p.permission_name,
                          N' ' + QUOTENAME(COL_NAME(p.major_id, NULLIF(p.minor_id, 0)), '(')), N', ')
            WITHIN GROUP (ORDER BY p.permission_name)  AS [Qué tiene prohibido]
FROM    sys.database_permissions AS p
JOIN    sys.database_principals  AS r ON r.principal_id = p.grantee_principal_id
CROSS APPLY (SELECT IIF(p.class = 3,                  -- 3 = esquema completo
                        CONCAT(N'TODO el esquema ', SCHEMA_NAME(p.major_id)),
                        CONCAT(OBJECT_SCHEMA_NAME(p.major_id), N'.', OBJECT_NAME(p.major_id))) AS Objeto) AS o
WHERE   p.state = 'D'                                 -- D = DENY
  AND   r.name LIKE 'rol[_]%'
GROUP BY r.name, o.Objeto
ORDER BY r.name, o.Objeto;
GO

/* ── LA PRUEBA ────────────────────────────────────────────────────────────
   Nos hacemos pasar por un estudiante e intentamos leer las contraseñas.
   TRY intenta hacerlo. Si falla, CATCH atrapa el error y lo muestra.     */

BEGIN TRY
    EXECUTE AS USER = 'demo_estudiante';                        -- ahora soy un estudiante
    EXEC (N'SELECT ClaveHash FROM Academico.Usuario;');         -- intento ver contraseñas
    REVERT;                                                     -- vuelvo a ser yo
END TRY
BEGIN CATCH
    REVERT;
    SELECT  N'BLOQUEADO: el estudiante no puede ver contraseñas' AS Resultado,
            ERROR_NUMBER()   AS [N.º de error],
            ERROR_MESSAGE()  AS [Lo que respondió SQL Server];
END CATCH;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 3 · FASE 2 · LAS 3 OPERACIONES MÁS IMPORTANTES                 ║
   ╚══════════════════════════════════════════════════════════════════════╝
   Son procedimientos almacenados: "recetas" guardadas en la base.

      1. usp_Postular                  el estudiante postula
      2. usp_CambiarEstadoPostulacion  la empresa acepta o rechaza
      3. usp_VerificarEmpresa          el admin aprueba a una empresa

   Todas cumplen ACID. En fácil:

      A · Atomicidad    O se hace TODO o no se hace NADA
      C · Consistencia  Siempre se respetan las reglas
      I · Aislamiento   Dos personas a la vez no se estorban
      D · Durabilidad   Lo confirmado no se pierde

   Las tres tienen esta forma:

      BEGIN TRY
          BEGIN TRANSACTION     empieza
             revisar reglas     si una falla, salta al CATCH
             guardar cambios
          COMMIT                todo bien: se confirma
      END TRY
      BEGIN CATCH
          ROLLBACK              algo falló: se deshace todo
          anotar el error       queda en la auditoría
      END CATCH                                                           */

SELECT  CONCAT(OBJECT_SCHEMA_NAME(p.object_id), N'.', p.name) AS Procedimiento,
        d.value AS [Qué hace]
FROM    sys.procedures          AS p
JOIN    sys.extended_properties AS d ON d.major_id = p.object_id
                                    AND d.minor_id = 0
                                    AND d.class    = 1
                                    AND d.name     = N'MS_Description'
ORDER BY d.value;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 4 · FASE 2 · CUANDO TODO SALE BIEN                             ║
   ╚══════════════════════════════════════════════════════════════════════╝
   Un estudiante o egresado postula. Con UNA sola orden se escriben TRES tablas:

      Postulacion           su solicitud
      PostulacionHistorial  la anota un trigger, solo
      Notificacion          el aviso a la empresa

   Es un ensayo: al final hacemos ROLLBACK y no queda ningún cambio.
   Así se puede repetir las veces que haga falta.                         */

DECLARE @Estudiante INT, @Oferta INT, @Postulacion INT;

-- Buscamos un estudiante o egresado y una oferta que cumplan los requisitos
SELECT TOP (1) @Estudiante = u.UsuarioId, @Oferta = o.OfertaId
FROM    Academico.Usuario   AS u
JOIN    Bolsa.OfertaCarrera AS oc ON oc.CarreraId = u.CarreraId
JOIN    Bolsa.Oferta        AS o  ON o.OfertaId   = oc.OfertaId
JOIN    Bolsa.Empresa       AS e  ON e.EmpresaId  = o.EmpresaId
WHERE   u.Rol IN ('estudiante', 'egresado') AND u.Activo = 1 AND u.CvRuta IS NOT NULL
  AND   o.Activa = 1 AND e.Estado = 'verificada'
  AND   e.PropietarioId IS NOT NULL
  AND   (u.Rol = 'egresado'
         OR (o.SoloEgresados = 0 AND u.Ciclo >= ISNULL(o.CicloMinimo, 1)))
  AND   NOT EXISTS (SELECT 1 FROM Bolsa.Postulacion AS p
                    WHERE p.OfertaId = o.OfertaId AND p.EstudianteId = u.UsuarioId)
  AND   o.Vacantes > (SELECT COUNT(*) FROM Bolsa.Postulacion AS p
                      WHERE p.OfertaId = o.OfertaId AND p.Estado = 'aceptado')
ORDER BY o.FechaLimite DESC, u.UsuarioId;

BEGIN TRY
    BEGIN TRANSACTION;                                          -- empieza el ensayo

    -- Si la convocatoria ya venció, la ampliamos solo durante el ensayo
    UPDATE Bolsa.Oferta
    SET    FechaLimite = DATEADD(DAY, 30, SYSDATETIME())
    WHERE  OfertaId = @Oferta AND FechaLimite < CAST(SYSDATETIME() AS DATE);

    EXEC Bolsa.usp_Postular @EstudianteId  = @Estudiante,
                            @OfertaId      = @Oferta,
                            @PostulacionId = @Postulacion OUTPUT;

    SELECT N'1. Postulacion' AS Tabla, CONCAT(u.Nombres, N' ', u.Apellidos) AS Estudiante,
           o.Titulo AS Oferta, p.Estado
    FROM   Bolsa.Postulacion AS p
    JOIN   Academico.Usuario AS u ON u.UsuarioId = p.EstudianteId
    JOIN   Bolsa.Oferta      AS o ON o.OfertaId  = p.OfertaId
    WHERE  p.PostulacionId = @Postulacion;

    SELECT N'2. PostulacionHistorial' AS Tabla, EstadoNuevo, Nota, UsuarioBD, FechaHora
    FROM   Auditoria.PostulacionHistorial
    WHERE  PostulacionId = @Postulacion;

    SELECT TOP (1) N'3. Notificacion' AS Tabla, Titulo, Cuerpo
    FROM   Bolsa.Notificacion
    WHERE  ActorId = @Estudiante AND Tipo = 'postulacion'
    ORDER BY NotificacionId DESC;

    ROLLBACK TRANSACTION;                                       -- termina el ensayo
    SELECT N'ROLLBACK: el ensayo se deshizo' AS Resultado,
           (SELECT COUNT(*) FROM Bolsa.Postulacion
            WHERE PostulacionId = @Postulacion) AS [Filas que quedaron];
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT N'No se pudo hacer el ensayo' AS Resultado, ERROR_MESSAGE() AS Motivo;
END CATCH;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 5 · FASE 2 · CUANDO SE ROMPE UNA REGLA                         ║
   ╚══════════════════════════════════════════════════════════════════════╝
   Regla: solo postulan estudiantes y egresados.
   ¿Qué pasa si lo intenta un administrador?

      se rompe la regla → ROLLBACK → no se guarda nada
                                   → el intento queda anotado             */

DECLARE @Admin INT = (SELECT MIN(UsuarioId) FROM Academico.Usuario WHERE Rol = 'admin');

BEGIN TRY
    EXEC Bolsa.usp_Postular @EstudianteId = @Admin, @OfertaId = 1;
END TRY
BEGIN CATCH
    SELECT  N'RECHAZADO: se hizo ROLLBACK' AS Resultado,
            ERROR_NUMBER()   AS [N.º de error],
            ERROR_MESSAGE()  AS [Regla que se rompió];
END CATCH;

-- El intento fallido quedó registrado: qué, quién y cuándo
SELECT TOP (1) Procedimiento, NumeroError, Mensaje, UsuarioBD, FechaHora
FROM    Auditoria.ErrorTransaccion
ORDER BY ErrorId DESC;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 6 · FASE 2 · LOS TRIGGERS Y LA AUDITORÍA                       ║
   ╚══════════════════════════════════════════════════════════════════════╝
   Un trigger es una ALARMA: se activa sola cuando algo cambia.

      AFTER       actúa DESPUÉS del cambio  → lo anota en el historial
      INSTEAD OF  actúa EN LUGAR del cambio → lo impide o lo reemplaza    */

SELECT  t.name AS [Trigger],
        CONCAT(OBJECT_SCHEMA_NAME(t.parent_id), N'.', OBJECT_NAME(t.parent_id)) AS [Vigila la tabla],
        IIF(t.is_instead_of_trigger = 1, N'INSTEAD OF', N'AFTER') AS Tipo
FROM    sys.triggers AS t
WHERE   t.parent_class = 1
ORDER BY Tipo, [Vigila la tabla];
GO

/* ── LA PRUEBA ────────────────────────────────────────────────────────────
   Intentamos alterar el historial, como quien quiere borrar huellas.     */

BEGIN TRY
    UPDATE Auditoria.PostulacionHistorial
    SET    Nota = N'Aquí no pasó nada'
    WHERE  HistorialId = (SELECT MIN(HistorialId) FROM Auditoria.PostulacionHistorial);
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT  N'IMPEDIDO: la auditoría no se puede alterar' AS Resultado,
            ERROR_NUMBER()   AS [N.º de error],
            ERROR_MESSAGE()  AS [Lo que respondió el trigger];
END CATCH;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 7 · FASE 3 · CÓMO SE CONECTAN LAS TABLAS                       ║
   ╚══════════════════════════════════════════════════════════════════════╝
   Clave primaria (PK) = el DNI de cada fila: no se repite.
   Clave foránea  (FK) = una fila que apunta al DNI de otra tabla.

   Nuestras 7 tablas centrales:

      Carrera ──► Usuario ──► Empresa ──► Oferta ──► Postulacion
         │           │                      │             ▲   │
         │           └──────── postula ─────┼─────────────┘   │
         └────────► OfertaCarrera ◄─────────┘                 ▼
                                                  PostulacionHistorial

   Esta consulta muestra solo las FK que CRUZAN de un esquema a otro.     */

SELECT  CONCAT(OBJECT_SCHEMA_NAME(f.parent_object_id), N'.', OBJECT_NAME(f.parent_object_id))         AS [Esta tabla],
        COL_NAME(c.parent_object_id, c.parent_column_id)                                              AS [Con esta columna],
        CONCAT(OBJECT_SCHEMA_NAME(f.referenced_object_id), N'.', OBJECT_NAME(f.referenced_object_id)) AS [Apunta a]
FROM    sys.foreign_keys        AS f
JOIN    sys.foreign_key_columns AS c ON c.constraint_object_id = f.object_id
WHERE   OBJECT_SCHEMA_NAME(f.parent_object_id) <> OBJECT_SCHEMA_NAME(f.referenced_object_id)
ORDER BY [Esta tabla], [Con esta columna];
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PASO 8 · FASE 3 · CTE Y FUNCIONES DE VENTANA                        ║
   ╚══════════════════════════════════════════════════════════════════════╝
   CTE (WITH ...)    una tabla temporal con nombre, para ordenar la consulta
   RANK() OVER       pone puestos: 1.º, 2.º, 3.º
   SUM()  OVER ()    suma todo SIN juntar las filas

   Pregunta: ¿qué empresas reciben más postulaciones?                     */

WITH PorEmpresa AS (                                            -- primero contamos
    SELECT  e.NombreCorto           AS Empresa,
            COUNT(p.PostulacionId)  AS Postulaciones
    FROM        Bolsa.Empresa     AS e
    JOIN        Bolsa.Oferta      AS o ON o.EmpresaId = e.EmpresaId
    LEFT JOIN   Bolsa.Postulacion AS p ON p.OfertaId  = o.OfertaId
    WHERE   e.Estado = 'verificada'
    GROUP BY e.EmpresaId, e.NombreCorto
)
SELECT  RANK() OVER (ORDER BY Postulaciones DESC)  AS Puesto,   -- luego damos el puesto
        Empresa,
        Postulaciones,
        CAST(100.0 * Postulaciones / NULLIF(SUM(Postulaciones) OVER (), 0)
             AS DECIMAL(5,1))                      AS [% del total]
FROM    PorEmpresa
ORDER BY Puesto, Empresa;
GO

/* ── OTRA: LAG() mira la fila ANTERIOR ────────────────────────────────────
   Seguimos una postulación paso a paso y contamos los días entre etapas.
   Esto es posible gracias a la auditoría, que guarda cada fecha.         */

DECLARE @Ejemplo INT = (SELECT TOP (1) PostulacionId          -- la que tiene más pasos
                        FROM   Auditoria.PostulacionHistorial
                        GROUP BY PostulacionId
                        ORDER BY COUNT(*) DESC, PostulacionId);

SELECT  ROW_NUMBER() OVER (ORDER BY FechaHora, HistorialId)  AS Paso,
        EstadoNuevo                                          AS Estado,
        CAST(FechaHora AS DATE)                              AS Fecha,
        DATEDIFF(DAY, LAG(FechaHora) OVER (ORDER BY FechaHora, HistorialId), FechaHora)
                                                             AS [Días desde el paso anterior]
FROM    Auditoria.PostulacionHistorial
WHERE   PostulacionId = @Ejemplo
ORDER BY Paso;
GO


/* ╔══════════════════════════════════════════════════════════════════════╗
   ║  PARA CERRAR · EL PROYECTO EN 4 FRASES                               ║
   ╠══════════════════════════════════════════════════════════════════════╣
   ║  1. ORDEN      3 esquemas separan personas, negocio y auditoría.     ║
   ║  2. SEGURIDAD  5 roles, y DENY protege los datos sensibles.          ║
   ║  3. CONFIANZA  Cada operación se hace completa o no se hace.         ║
   ║  4. MEMORIA    Los cambios importantes se registran y no se borran.  ║
   ╚══════════════════════════════════════════════════════════════════════╝

   PREGUNTAS QUE PODRÍA HACER EL DOCENTE
   ─────────────────────────────────────
   ¿Por qué 3 esquemas?
      Para ordenar por tema y dar permisos por área.

   Si la tabla está prohibida, ¿cómo postula el estudiante?
      Con el procedimiento. Puede ejecutarlo, pero no tocar la tabla.
      Así nadie se salta las reglas.

   ¿Por qué INSTEAD OF en la auditoría y no AFTER?
      Porque impide el cambio antes de que ocurra. AFTER tendría que
      dejarlo pasar y después deshacerlo.

   ¿Para qué sirven UPDLOCK y HOLDLOCK?
      Reservan la oferta mientras se revisa. Así dos personas no ocupan
      la última vacante al mismo tiempo.

   ¿Los datos son reales?
      No. Las personas y empresas son inventadas para las pruebas.

                        ¡Gracias por su atención!                         */
