/* =====================================================================
   TalentoMDD · 07 · Consultas analíticas (Fase 3)
   Demuestran que el modelo soporta funciones de ventana y CTEs:
   el historial de Auditoria.PostulacionHistorial y las tablas puente
   (OfertaCarrera) son las que hacen posibles estos reportes.
   ===================================================================== */
USE TalentoMDD;
GO
SET NOCOUNT ON;

/* ---------------------------------------------------------------------
   1. Ranking de empresas por postulaciones recibidas y tasa de aceptación
      CTE + RANK() + porcentaje sobre el total con SUM() OVER ()
   --------------------------------------------------------------------- */
WITH PorEmpresa AS (
    SELECT e.EmpresaId, e.NombreCorto,
           COUNT(p.PostulacionId)                                   AS Postulaciones,
           SUM(CASE WHEN p.Estado = 'aceptado' THEN 1 ELSE 0 END)   AS Aceptados
    FROM Bolsa.Empresa AS e
    JOIN Bolsa.Oferta AS o ON o.EmpresaId = e.EmpresaId
    LEFT JOIN Bolsa.Postulacion AS p ON p.OfertaId = o.OfertaId
    WHERE e.Estado = 'verificada'
    GROUP BY e.EmpresaId, e.NombreCorto
)
SELECT RANK() OVER (ORDER BY Postulaciones DESC)                          AS Puesto,
       NombreCorto                                                         AS Empresa,
       Postulaciones,
       CAST(100.0 * Postulaciones / SUM(Postulaciones) OVER () AS DECIMAL(5,1)) AS PctDelTotal,
       Aceptados,
       CAST(100.0 * Aceptados / NULLIF(Postulaciones, 0) AS DECIMAL(5,1))  AS TasaAceptacion
FROM PorEmpresa
ORDER BY Puesto;

/* ---------------------------------------------------------------------
   2. Tiempo de respuesta: días entre cada cambio de estado
      LAG() sobre la auditoría, luego promedio por empresa y transición
   --------------------------------------------------------------------- */
WITH Pasos AS (
    SELECT h.PostulacionId, h.EstadoNuevo, h.FechaHora,
           LAG(h.EstadoNuevo) OVER (PARTITION BY h.PostulacionId ORDER BY h.FechaHora, h.HistorialId) AS EstadoPrevio,
           LAG(h.FechaHora)   OVER (PARTITION BY h.PostulacionId ORDER BY h.FechaHora, h.HistorialId) AS FechaPrevia
    FROM Auditoria.PostulacionHistorial AS h
)
SELECT e.NombreCorto AS Empresa,
       CONCAT(s.EstadoPrevio, N' → ', s.EstadoNuevo) AS Transicion,
       COUNT(*) AS Casos,
       CAST(AVG(DATEDIFF(HOUR, s.FechaPrevia, s.FechaHora) / 24.0) AS DECIMAL(6,1)) AS DiasPromedio
FROM Pasos AS s
JOIN Bolsa.Postulacion AS p ON p.PostulacionId = s.PostulacionId
JOIN Bolsa.Oferta AS o ON o.OfertaId = p.OfertaId
JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
WHERE s.EstadoPrevio IS NOT NULL
GROUP BY e.NombreCorto, s.EstadoPrevio, s.EstadoNuevo
ORDER BY Empresa, MIN(s.FechaHora);

/* ---------------------------------------------------------------------
   3. Postulaciones por mes: acumulado y variación frente al mes anterior
      SUM() OVER (ORDER BY ... ROWS UNBOUNDED PRECEDING) + LAG()
   --------------------------------------------------------------------- */
WITH PorMes AS (
    SELECT DATEFROMPARTS(YEAR(CreadoEn), MONTH(CreadoEn), 1) AS Mes, COUNT(*) AS Postulaciones
    FROM Bolsa.Postulacion
    GROUP BY DATEFROMPARTS(YEAR(CreadoEn), MONTH(CreadoEn), 1)
)
SELECT FORMAT(Mes, 'yyyy-MM') AS Mes,
       Postulaciones,
       SUM(Postulaciones) OVER (ORDER BY Mes ROWS UNBOUNDED PRECEDING) AS Acumulado,
       Postulaciones - LAG(Postulaciones) OVER (ORDER BY Mes)          AS VariacionVsMesAnterior
FROM PorMes
ORDER BY Mes;

/* ---------------------------------------------------------------------
   4. Embudo por carrera: cuántos llegan a cada etapa
      CTE con el estado más avanzado alcanzado (según la auditoría)
   --------------------------------------------------------------------- */
WITH Alcanzado AS (
    SELECT h.PostulacionId,
           MAX(CASE h.EstadoNuevo WHEN 'postulado' THEN 1 WHEN 'revision' THEN 2
                                  WHEN 'entrevista' THEN 3 WHEN 'aceptado' THEN 4 ELSE 0 END) AS Nivel
    FROM Auditoria.PostulacionHistorial AS h
    GROUP BY h.PostulacionId
),
PorCarrera AS (
    SELECT c.Nombre AS Carrera,
           COUNT(*)                                        AS Postularon,
           SUM(CASE WHEN a.Nivel >= 2 THEN 1 ELSE 0 END)   AS LlegaronARevision,
           SUM(CASE WHEN a.Nivel >= 3 THEN 1 ELSE 0 END)   AS LlegaronAEntrevista,
           SUM(CASE WHEN a.Nivel = 4 THEN 1 ELSE 0 END)    AS Aceptados
    FROM Alcanzado AS a
    JOIN Bolsa.Postulacion AS p ON p.PostulacionId = a.PostulacionId
    JOIN Academico.Usuario AS u ON u.UsuarioId = p.EstudianteId
    JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
    GROUP BY c.Nombre
)
SELECT Carrera, Postularon, LlegaronARevision, LlegaronAEntrevista, Aceptados,
       CAST(100.0 * Aceptados / Postularon AS DECIMAL(5,1)) AS TasaAceptacion,
       DENSE_RANK() OVER (ORDER BY 1.0 * Aceptados / Postularon DESC) AS PuestoEmpleabilidad
FROM PorCarrera
ORDER BY PuestoEmpleabilidad, Carrera;

/* ---------------------------------------------------------------------
   5. Las 2 ofertas más demandadas de cada carrera
      ROW_NUMBER() OVER (PARTITION BY carrera ...)
   --------------------------------------------------------------------- */
WITH Demanda AS (
    SELECT c.Nombre AS Carrera, o.Titulo, e.NombreCorto AS Empresa, COUNT(p.PostulacionId) AS Postulaciones,
           ROW_NUMBER() OVER (PARTITION BY c.CarreraId ORDER BY COUNT(p.PostulacionId) DESC, o.OfertaId) AS Puesto
    FROM Bolsa.OfertaCarrera AS oc
    JOIN Academico.Carrera AS c ON c.CarreraId = oc.CarreraId
    JOIN Bolsa.Oferta AS o ON o.OfertaId = oc.OfertaId
    JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId
    LEFT JOIN Bolsa.Postulacion AS p ON p.OfertaId = o.OfertaId
    GROUP BY c.CarreraId, c.Nombre, o.OfertaId, o.Titulo, e.NombreCorto
)
SELECT Carrera, Puesto, Titulo, Empresa, Postulaciones
FROM Demanda
WHERE Puesto <= 2
ORDER BY Carrera, Puesto;

/* ---------------------------------------------------------------------
   6. Estudiantes por nivel de actividad (cuartiles)
      NTILE(4) sobre el número de postulaciones
   --------------------------------------------------------------------- */
WITH Actividad AS (
    SELECT u.UsuarioId, CONCAT(u.Nombres, N' ', u.Apellidos) AS Estudiante, c.Nombre AS Carrera,
           COUNT(p.PostulacionId) AS Postulaciones,
           MAX(p.CreadoEn) AS UltimaPostulacion
    FROM Academico.Usuario AS u
    JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
    LEFT JOIN Bolsa.Postulacion AS p ON p.EstudianteId = u.UsuarioId
    WHERE u.Rol IN ('estudiante', 'egresado')
    GROUP BY u.UsuarioId, u.Nombres, u.Apellidos, c.Nombre
)
SELECT TOP (15) Estudiante, Carrera, Postulaciones,
       NTILE(4) OVER (ORDER BY Postulaciones DESC, UltimaPostulacion DESC) AS Cuartil,
       CAST(UltimaPostulacion AS DATE) AS UltimaPostulacion
FROM Actividad
ORDER BY Cuartil, Postulaciones DESC;

/* ---------------------------------------------------------------------
   7. Red de la comunidad hasta 3 saltos desde un estudiante
      CTE recursiva sobre Academico.Conexion
   --------------------------------------------------------------------- */
DECLARE @Origen INT = (SELECT MIN(UsuarioId) FROM Academico.Conexion AS c
                       JOIN Academico.Usuario AS u ON u.UsuarioId = c.DeUsuarioId);
WITH Red AS (
    SELECT c.AUsuarioId AS UsuarioId, 1 AS Saltos,
           CAST(CONCAT('/', @Origen, '/', c.AUsuarioId, '/') AS VARCHAR(400)) AS Camino
    FROM Academico.Conexion AS c
    WHERE c.DeUsuarioId = @Origen
    UNION ALL
    SELECT c.AUsuarioId, r.Saltos + 1,
           CAST(CONCAT(r.Camino, c.AUsuarioId, '/') AS VARCHAR(400))
    FROM Red AS r
    JOIN Academico.Conexion AS c ON c.DeUsuarioId = r.UsuarioId
    WHERE r.Saltos < 3
      AND r.Camino NOT LIKE CONCAT('%/', c.AUsuarioId, '/%')       -- evita ciclos
)
SELECT MIN(r.Saltos) AS Grado, CONCAT(u.Nombres, N' ', u.Apellidos) AS Persona, c.Nombre AS Carrera
FROM Red AS r
JOIN Academico.Usuario AS u ON u.UsuarioId = r.UsuarioId
LEFT JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
WHERE r.UsuarioId <> @Origen
GROUP BY r.UsuarioId, u.Nombres, u.Apellidos, c.Nombre
ORDER BY Grado, Persona
OPTION (MAXRECURSION 50);
GO
