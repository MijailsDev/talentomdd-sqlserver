/* =====================================================================
   TalentoMDD · 06 · Datos de prueba (Fase 3)

   Todo es ficticio: personas, empresas, correos y RUC son de prueba
   (los RUC se generan con un dígito verificador válido).

   Las postulaciones simulan seis meses de uso del portal. Para poder
   fechar el historial en el pasado, el trigger de historial se
   deshabilita SOLO durante la carga y se vuelve a habilitar al final.
   ===================================================================== */
USE TalentoMDD;
GO
SET NOCOUNT ON;
EXEC sys.sp_set_session_context @key = N'UsuarioId', @value = NULL;

DECLARE @Hoy DATETIME2(0) = SYSDATETIME();

/* ---------------------------------------------------------------------
   Catálogos
   --------------------------------------------------------------------- */
INSERT INTO Academico.Facultad (Codigo, Nombre) VALUES
    ('ing', N'Facultad de Ingeniería'),
    ('eco', N'Facultad de Ecoturismo');

INSERT INTO Academico.Carrera (FacultadId, Codigo, Nombre, Icono)
SELECT f.FacultadId, c.Codigo, c.Nombre, c.Icono
FROM (VALUES
    ('ing', 'sis',  N'Ingeniería de Sistemas e Informática', 'computer'),
    ('ing', 'agro', N'Ingeniería Agroindustrial',            'agriculture'),
    ('ing', 'for',  N'Ingeniería Forestal y Medio Ambiente', 'forest'),
    ('eco', 'ecot', N'Ecoturismo',                           'hiking'),
    ('eco', 'cont', N'Contabilidad y Finanzas',              'calculate')
) AS c (Facultad, Codigo, Nombre, Icono)
JOIN Academico.Facultad AS f ON f.Codigo = c.Facultad;

INSERT INTO Academico.Habilidad (Nombre) VALUES
    (N'SQL'), (N'Python'), (N'Java'), (N'Excel'), (N'Power BI'), (N'Redes'), (N'Control de calidad'),
    (N'HACCP'), (N'Inventario forestal'), (N'SIG (ArcGIS)'), (N'Atención al cliente'), (N'Inglés'),
    (N'Contabilidad gubernamental'), (N'Guiado turístico');

/* ---------------------------------------------------------------------
   Usuarios
   --------------------------------------------------------------------- */
INSERT INTO Academico.Usuario (Rol, Nombres, Apellidos, Correo, ClaveHash, Titular) VALUES
    ('admin',   N'Oficina de', N'Empleabilidad', N'empleabilidad.prueba@unamad.edu.pe', Academico.fn_ClaveHash(N'demo-admin', CRYPT_GEN_RANDOM(16)), N'Oficina de Empleabilidad y Seguimiento al Egresado'),
    ('docente', N'Rosa',       N'Quispe Huamán', N'rquispe.prueba@unamad.edu.pe',       Academico.fn_ClaveHash(N'demo-docente', CRYPT_GEN_RANDOM(16)), N'Docente de la UNAMAD'),
    ('empresa', N'Lucía',      N'Torres Vega',   N'rrhh@amazoniacodelab-prueba.pe',      Academico.fn_ClaveHash(N'demo-empresa1', CRYPT_GEN_RANDOM(16)), N'Representante de empresa'),
    ('empresa', N'Jorge',      N'Mamani Ccori',  N'gerencia@castanastambopata-prueba.pe', Academico.fn_ClaveHash(N'demo-empresa2', CRYPT_GEN_RANDOM(16)), N'Representante de empresa'),
    ('empresa', N'Patricia',   N'Rojas Salas',   N'admin@contadoresmdd-prueba.pe',       Academico.fn_ClaveHash(N'demo-empresa3', CRYPT_GEN_RANDOM(16)), N'Representante de empresa');

-- 48 estudiantes y egresados (nombres de una lista de 24, apellidos combinados)
WITH Nombres AS (
    SELECT * FROM (VALUES
        (1, N'Ana', N'Huamán Ríos'), (2, N'Luis', N'Condori Paz'), (3, N'María', N'Flores Quispe'),
        (4, N'Diego', N'Sánchez Lima'), (5, N'Carla', N'Mendoza Ruiz'), (6, N'José', N'Ramírez Tito'),
        (7, N'Sofía', N'Chávez Ortiz'), (8, N'Miguel', N'Vargas Soto'), (9, N'Lucero', N'Apaza Cruz'),
        (10, N'Renzo', N'Gutiérrez Alvarado'), (11, N'Valeria', N'Pinedo Salazar'), (12, N'Óscar', N'Ccahuana Rojas'),
        (13, N'Fiorella', N'Mamani Castro'), (14, N'Kevin', N'Ticona Durand'), (15, N'Andrea', N'Paredes Luna'),
        (16, N'Bruno', N'Escobar Mejía'), (17, N'Camila', N'Yupanqui Torres'), (18, N'Erick', N'Valdivia Pérez'),
        (19, N'Gabriela', N'Hurtado Inca'), (20, N'Hugo', N'Arévalo Silva'), (21, N'Isabel', N'Ccori Navarro'),
        (22, N'Jhon', N'Llerena Vílchez'), (23, N'Karen', N'Ochoa Medina'), (24, N'Marco', N'Zúñiga Ramos')
    ) AS n (i, Nombres, Apellidos)
),
Numeros AS (
    SELECT TOP (48) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects
),
Carreras AS (
    SELECT CarreraId, ROW_NUMBER() OVER (ORDER BY CarreraId) - 1 AS k FROM Academico.Carrera
),
Datos AS (
    SELECT x.i, n.Nombres, a.Apellidos,
           CASE WHEN x.i % 6 = 0 THEN 'egresado' ELSE 'estudiante' END AS Rol,
           CONCAT(CASE WHEN x.i % 6 = 0 THEN '1912' ELSE '2322' END, RIGHT(CONCAT('0000', x.i), 4)) AS Codigo
    FROM Numeros AS x
    JOIN Nombres AS n ON n.i = (x.i - 1) % 24 + 1
    JOIN Nombres AS a ON a.i = (x.i * 5 + (x.i - 1) / 24 * 7) % 24 + 1
)
INSERT INTO Academico.Usuario (Rol, Nombres, Apellidos, Correo, ClaveHash, CodigoEstudiante, Telefono, CarreraId,
                               Ciclo, AnioEgreso, Titular, CvRuta, CvNombre, CreadoEn)
SELECT d.Rol, d.Nombres, d.Apellidos,
       CONCAT(d.Codigo, N'@unamad.edu.pe'),
       Academico.fn_ClaveHash(CONCAT(N'demo-', d.Codigo), CRYPT_GEN_RANDOM(16)),
       d.Codigo,
       CONCAT('9', RIGHT(CONCAT('00000000', (d.i * 7919381) % 100000000), 8)),
       c.CarreraId,
       CASE WHEN d.Rol = 'egresado' THEN NULL ELSE 3 + (d.i * 7) % 8 END,
       CASE WHEN d.Rol = 'egresado' THEN 2024 + d.i % 2 END,
       CASE WHEN d.Rol = 'egresado' THEN N'Egresado/a de la UNAMAD' ELSE N'Estudiante de la UNAMAD' END,
       CASE WHEN d.i IN (5, 17, 31) THEN NULL ELSE CONCAT(N'cvs/', d.Codigo, N'/cv.pdf') END,
       CASE WHEN d.i IN (5, 17, 31) THEN NULL ELSE N'CV.pdf' END,
       DATEADD(DAY, -200 + d.i, @Hoy)
FROM Datos AS d
JOIN Carreras AS c ON c.k = d.i % 5;

-- Cuenta de control interno: solo lee la auditoría
INSERT INTO Academico.Usuario (Rol, Nombres, Apellidos, Correo, ClaveHash, Titular) VALUES
    ('auditor', N'Elva', N'Salas Pinto', N'auditoria.prueba@unamad.edu.pe', Academico.fn_ClaveHash(N'demo-auditor', CRYPT_GEN_RANDOM(16)), N'Control interno');

-- 3 habilidades por estudiante
INSERT INTO Academico.UsuarioHabilidad (UsuarioId, HabilidadId)
SELECT DISTINCT u.UsuarioId, h.HabilidadId
FROM Academico.Usuario AS u
CROSS APPLY (VALUES (u.UsuarioId % 14 + 1), ((u.UsuarioId * 3) % 14 + 1), ((u.UsuarioId * 5) % 14 + 1)) AS x (HabilidadId)
JOIN Academico.Habilidad AS h ON h.HabilidadId = x.HabilidadId
WHERE u.Rol IN ('estudiante', 'egresado');

/* ---------------------------------------------------------------------
   Empresas (el trigger AFTER INSERT registra el alta en la auditoría)
   --------------------------------------------------------------------- */
INSERT INTO Bolsa.Empresa (Slug, PropietarioId, Estado, Nombre, NombreCorto, RazonSocial, Ruc, Sector, Descripcion,
                           Distrito, Telefono, Correo, RepNombre, RepCargo, RepCorreo, RepTelefono, AnioAlianza, CreadoEn)
SELECT e.Slug, u.UsuarioId, e.Estado, e.Nombre, e.NombreCorto, e.Nombre,
       -- RUC ficticio con dígito verificador válido; 'selva-digital' lleva uno inválido a propósito
       CASE WHEN e.RucInvalido = 1
            THEN e.BaseRuc + CAST((CAST(Bolsa.fn_RucDigitoVerificador(e.BaseRuc) AS INT) + 1) % 10 AS CHAR(1))
            ELSE e.BaseRuc + Bolsa.fn_RucDigitoVerificador(e.BaseRuc) END,
       e.Sector, e.Descripcion, e.Distrito, e.Telefono, e.Correo, e.RepNombre, e.RepCargo, e.RepCorreo, e.RepTelefono,
       e.Anio, DATEADD(DAY, -e.DiasAtras, @Hoy)
FROM (VALUES
    ('amazonia-code-lab', N'rrhh@amazoniacodelab-prueba.pe', 'verificada', N'Amazonía Code Lab S.A.C.', N'Amazonía Code Lab', '2099900001', 0,
     N'Tecnología · Desarrollo de software', N'Estudio de software que desarrolla sistemas web para instituciones de Madre de Dios.', N'Tambopata',
     '082500101', N'contacto@amazoniacodelab-prueba.pe', N'Lucía Torres Vega', N'Jefa de talento', N'ltorres@amazoniacodelab-prueba.pe', '987000101', 2022, 400),
    ('castanas-tambopata', N'gerencia@castanastambopata-prueba.pe', 'verificada', N'Castañas del Tambopata S.A.C.', N'Castañas Tambopata', '2099900002', 0,
     N'Agroindustria · Castaña amazónica', N'Planta de selección y envasado de castaña para exportación.', N'Tambopata',
     '082500102', N'info@castanastambopata-prueba.pe', N'Jorge Mamani Ccori', N'Gerente general', N'jmamani@castanastambopata-prueba.pe', '987000102', 2021, 390),
    ('forestal-manu', NULL, 'verificada', N'Consultora Forestal Manu E.I.R.L.', N'Forestal Manu', '2099900003', 0,
     N'Consultoría forestal y ambiental', N'Inventarios forestales, planes de manejo y monitoreo de fauna.', N'Manu',
     '082500103', N'contacto@forestalmanu-prueba.pe', N'Raúl Pinto Arce', N'Gerente técnico', N'rpinto@forestalmanu-prueba.pe', '987000103', 2023, 380),
    ('tambopata-eco-lodge', NULL, 'verificada', N'Tambopata Eco Lodge S.A.C.', N'Tambopata Eco Lodge', '2099900004', 0,
     N'Turismo · Hospedaje', N'Albergue de ecoturismo en la Reserva Nacional Tambopata.', N'Tambopata',
     '082500104', N'reservas@tambopataecolodge-prueba.pe', N'Elena Saavedra Ruiz', N'Administradora', N'esaavedra@tambopataecolodge-prueba.pe', '987000104', 2020, 370),
    ('contadores-mdd', N'admin@contadoresmdd-prueba.pe', 'pendiente', N'Contadores Asociados MDD S.A.C.', N'Contadores MDD', '2099900005', 0,
     N'Servicios contables', N'Estudio contable para mypes de la región.', N'Tambopata',
     '082500105', N'contacto@contadoresmdd-prueba.pe', N'Patricia Rojas Salas', N'Socia', N'projas@contadoresmdd-prueba.pe', '987000105', 2026, 5),
    ('selva-digital', NULL, 'pendiente', N'Selva Digital E.I.R.L.', N'Selva Digital', '2099900006', 1,
     N'Marketing digital', N'Agencia de marketing digital.', N'Tambopata',
     '082500106', N'hola@selvadigital-prueba.pe', N'Iván Cáceres Loayza', N'Gerente', N'icaceres@selvadigital-prueba.pe', '987000106', 2026, 3)
) AS e (Slug, CorreoPropietario, Estado, Nombre, NombreCorto, BaseRuc, RucInvalido, Sector, Descripcion, Distrito,
        Telefono, Correo, RepNombre, RepCargo, RepCorreo, RepTelefono, Anio, DiasAtras)
LEFT JOIN Academico.Usuario AS u ON u.Correo = e.CorreoPropietario;

/* ---------------------------------------------------------------------
   Ofertas (DiasAtras = hace cuántos días se publicó)
   --------------------------------------------------------------------- */
DECLARE @Ofertas TABLE (
    n INT, Slug VARCHAR(120), Tipo VARCHAR(3), Titulo NVARCHAR(200), Modalidad NVARCHAR(10), CicloMinimo TINYINT,
    SoloEgresados BIT, Pago NVARCHAR(80), Remunerada BIT, Vacantes INT, DiasAtras INT, DiasAbierta INT,
    Carreras VARCHAR(100), Habilidades NVARCHAR(200)
);
INSERT INTO @Ofertas VALUES
    (1,  'amazonia-code-lab',   'pre', N'Practicante de desarrollo web',          N'Híbrido',    6, 0, N'S/ 1,025', 1, 2, 170, 45, 'sis',       N'SQL,Python,Java'),
    (2,  'amazonia-code-lab',   'pro', N'Analista de datos junior',               N'Remoto',  NULL, 1, N'S/ 2,200', 1, 1, 120, 40, 'sis,cont',  N'SQL,Power BI,Excel'),
    (3,  'amazonia-code-lab',   'pre', N'Practicante de soporte y redes',         N'Presencial', 5, 0, N'S/ 930',   1, 2,  30, 60, 'sis',       N'Redes'),
    (4,  'castanas-tambopata',  'pre', N'Practicante de control de calidad',      N'Presencial', 6, 0, N'S/ 1,025', 1, 3, 165, 45, 'agro',      N'Control de calidad,HACCP'),
    (5,  'castanas-tambopata',  'emp', N'Jefe de planta junior',                  N'Presencial', NULL, 1, N'S/ 3,000', 1, 1, 95, 30, 'agro',     N'HACCP,Excel'),
    (6,  'castanas-tambopata',  'pre', N'Asistente contable',                     N'Presencial', 7, 0, N'S/ 1,025', 1, 1,  25, 50, 'cont',      N'Excel,Contabilidad gubernamental'),
    (7,  'forestal-manu',       'pre', N'Practicante de inventario forestal',     N'Presencial', 6, 0, N'S/ 1,025', 1, 2, 145, 45, 'for',       N'Inventario forestal,SIG (ArcGIS)'),
    (8,  'forestal-manu',       'vol', N'Voluntariado en monitoreo de fauna',     N'Presencial', 3, 0, N'',         0, 4,  70, 40, 'for,ecot',  N'SIG (ArcGIS)'),
    (9,  'forestal-manu',       'pro', N'Especialista SIG',                       N'Híbrido', NULL, 1, N'S/ 2,800', 1, 1,  15, 45, 'for,sis',   N'SIG (ArcGIS),Python'),
    (10, 'tambopata-eco-lodge', 'pre', N'Practicante de guiado turístico',        N'Presencial', 5, 0, N'S/ 1,025', 1, 3, 160, 40, 'ecot',      N'Guiado turístico,Inglés,Atención al cliente'),
    (11, 'tambopata-eco-lodge', 'emp', N'Recepcionista bilingüe',                 N'Presencial', NULL, 0, N'S/ 1,500', 1, 1, 100, 30, 'ecot,cont', N'Inglés,Atención al cliente'),
    (12, 'tambopata-eco-lodge', 'pre', N'Practicante de marketing digital',       N'Remoto',     6, 0, N'S/ 1,025', 1, 1,  10, 40, 'ecot,sis',  N'Excel');

DECLARE @MapaOferta TABLE (n INT, OfertaId INT);

MERGE Bolsa.Oferta AS t
USING (
    SELECT o.*, e.EmpresaId, DATEADD(DAY, -o.DiasAtras, @Hoy) AS Publicada
    FROM @Ofertas AS o JOIN Bolsa.Empresa AS e ON e.Slug = o.Slug
) AS s
ON 1 = 0
WHEN NOT MATCHED THEN
    INSERT (EmpresaId, Tipo, Titulo, Modalidad, Lugar, CicloMinimo, SoloEgresados, Pago, Remunerada, Vacantes,
            FechaLimite, Descripcion, Funciones, Etapas, Horario, Duracion, Destacada, CreadoEn, ActualizadoEn)
    VALUES (s.EmpresaId, s.Tipo, s.Titulo, s.Modalidad, N'Puerto Maldonado', s.CicloMinimo, s.SoloEgresados, s.Pago,
            s.Remunerada, s.Vacantes, CAST(DATEADD(DAY, s.DiasAbierta, s.Publicada) AS DATE),
            CONCAT(N'Convocatoria de ', s.Titulo, N'.'), N'["Apoyo al equipo","Elaboración de informes"]',
            N'["Revisión de CV","Entrevista","Resultado"]', N'Lunes a viernes, 8:00 a 13:00', N'6 meses',
            CASE WHEN s.n IN (3, 9) THEN 1 ELSE 0 END, s.Publicada, s.Publicada)
OUTPUT s.n, inserted.OfertaId INTO @MapaOferta;

INSERT INTO Bolsa.OfertaCarrera (OfertaId, CarreraId)
SELECT m.OfertaId, c.CarreraId
FROM @Ofertas AS o
JOIN @MapaOferta AS m ON m.n = o.n
CROSS APPLY STRING_SPLIT(o.Carreras, ',') AS x
JOIN Academico.Carrera AS c ON c.Codigo = x.value;

INSERT INTO Bolsa.OfertaHabilidad (OfertaId, HabilidadId)
SELECT m.OfertaId, h.HabilidadId
FROM @Ofertas AS o
JOIN @MapaOferta AS m ON m.n = o.n
CROSS APPLY STRING_SPLIT(o.Habilidades, ',') AS x
JOIN Academico.Habilidad AS h ON h.Nombre = x.value;

/* ---------------------------------------------------------------------
   Postulaciones históricas con su línea de tiempo
   --------------------------------------------------------------------- */
-- Candidatos: estudiantes con CV, de la carrera de la oferta y que cumplen los requisitos
SELECT u.UsuarioId AS EstudianteId, o.OfertaId, o.Vacantes,
       CASE WHEN o.FechaLimite >= CAST(@Hoy AS DATE) THEN 1 ELSE 0 END AS Abierta,
       (u.UsuarioId * 3 + o.OfertaId * 5) % 7 AS k,
       DATEADD(HOUR, (u.UsuarioId * 7 + o.OfertaId) % 10 + 8,
               DATEADD(DAY, (u.UsuarioId + o.OfertaId) % 12, o.CreadoEn)) AS FechaPostulacion
INTO #Candidato
FROM Academico.Usuario AS u
JOIN Bolsa.OfertaCarrera AS oc ON oc.CarreraId = u.CarreraId
JOIN Bolsa.Oferta AS o ON o.OfertaId = oc.OfertaId
WHERE u.Rol IN ('estudiante', 'egresado')
  AND u.CvRuta IS NOT NULL
  AND (o.SoloEgresados = 0 OR u.Rol = 'egresado')
  AND (u.Rol = 'egresado' OR o.CicloMinimo IS NULL OR u.Ciclo >= o.CicloMinimo)
  AND (u.UsuarioId + o.OfertaId) % 5 <> 0;

-- Resultado final de cada candidato (las ofertas abiertas aún no tienen aceptados)
SELECT c.*,
       CASE WHEN c.Abierta = 1 AND c.k >= 3 THEN 'revision'
            WHEN c.k IN (0, 1) THEN 'postulado'
            WHEN c.k = 2 THEN 'revision'
            WHEN c.k = 3 THEN 'entrevista'
            WHEN c.k = 4 THEN 'aceptado'
            WHEN c.k = 5 THEN 'rech_rev'
            ELSE 'rech_post' END AS Ruta
INTO #Ruta
FROM #Candidato AS c;

-- No más aceptados que vacantes: el resto se rechaza tras la entrevista
WITH Orden AS (
    SELECT Ruta, ROW_NUMBER() OVER (PARTITION BY OfertaId ORDER BY FechaPostulacion) AS Puesto, Vacantes
    FROM #Ruta WHERE Ruta = 'aceptado'
)
UPDATE Orden SET Ruta = 'rech_ent' WHERE Puesto > Vacantes;

-- Pasos de cada ruta
SELECT r.EstudianteId, r.OfertaId, p.Paso, p.Estado, p.Nota,
       CASE WHEN f.Fecha > @Hoy THEN DATEADD(MINUTE, p.Paso * 10 - 60, @Hoy) ELSE f.Fecha END AS FechaHora
INTO #Paso
FROM #Ruta AS r
CROSS APPLY (VALUES
    (1, 'postulado',  N'Postulación enviada', 1),
    (2, 'revision',   N'',                     CASE WHEN r.Ruta IN ('revision', 'entrevista', 'aceptado', 'rech_rev', 'rech_ent') THEN 1 ELSE 0 END),
    (2, 'rechazado',  N'El perfil no se ajusta a la convocatoria.', CASE WHEN r.Ruta = 'rech_post' THEN 1 ELSE 0 END),
    (3, 'entrevista', N'',                     CASE WHEN r.Ruta IN ('entrevista', 'aceptado', 'rech_ent') THEN 1 ELSE 0 END),
    (3, 'rechazado',  N'Se eligió a otros postulantes.', CASE WHEN r.Ruta = 'rech_rev' THEN 1 ELSE 0 END),
    (4, 'aceptado',   N'¡Bienvenido/a al equipo!', CASE WHEN r.Ruta = 'aceptado' THEN 1 ELSE 0 END),
    (4, 'rechazado',  N'Vacantes cubiertas: convocatoria cerrada.', CASE WHEN r.Ruta = 'rech_ent' THEN 1 ELSE 0 END)
) AS p (Paso, Estado, Nota, Aplica)
CROSS APPLY (SELECT DATEADD(DAY, (p.Paso - 1) * (2 + (r.EstudianteId * p.Paso + r.OfertaId) % 6),
                            DATEADD(HOUR, (p.Paso - 1) * 3, r.FechaPostulacion)) AS Fecha) AS f
WHERE p.Aplica = 1;

-- Las fechas recortadas a «hoy» no pueden quedar antes del paso anterior
WITH Fechas AS (
    SELECT FechaHora, MAX(FechaHora) OVER (PARTITION BY EstudianteId, OfertaId ORDER BY Paso ROWS UNBOUNDED PRECEDING) AS Minima
    FROM #Paso
)
UPDATE Fechas SET FechaHora = Minima WHERE FechaHora < Minima;

ALTER TABLE Bolsa.Postulacion DISABLE TRIGGER trg_Postulacion_Historial;

INSERT INTO Bolsa.Postulacion (OfertaId, EstudianteId, Estado, Mensaje, CvRuta, CreadoEn, ActualizadoEn)
SELECT r.OfertaId, r.EstudianteId, ultimo.Estado, N'Me interesa mucho la convocatoria.', u.CvRuta,
       primero.FechaHora, ultimo.FechaHora
FROM #Ruta AS r
JOIN Academico.Usuario AS u ON u.UsuarioId = r.EstudianteId
JOIN #Paso AS primero ON primero.EstudianteId = r.EstudianteId AND primero.OfertaId = r.OfertaId AND primero.Paso = 1
CROSS APPLY (SELECT TOP 1 Estado, FechaHora FROM #Paso AS p
             WHERE p.EstudianteId = r.EstudianteId AND p.OfertaId = r.OfertaId
             ORDER BY p.Paso DESC) AS ultimo;

INSERT INTO Auditoria.PostulacionHistorial (PostulacionId, EstadoAnterior, EstadoNuevo, Nota, UsuarioAppId, FechaHora)
SELECT po.PostulacionId,
       LAG(p.Estado) OVER (PARTITION BY p.EstudianteId, p.OfertaId ORDER BY p.Paso),
       p.Estado, p.Nota,
       CASE WHEN p.Paso = 1 THEN p.EstudianteId ELSE e.PropietarioId END,
       p.FechaHora
FROM #Paso AS p
JOIN Bolsa.Postulacion AS po ON po.EstudianteId = p.EstudianteId AND po.OfertaId = p.OfertaId
JOIN Bolsa.Oferta AS o ON o.OfertaId = p.OfertaId
JOIN Bolsa.Empresa AS e ON e.EmpresaId = o.EmpresaId;

ALTER TABLE Bolsa.Postulacion ENABLE TRIGGER trg_Postulacion_Historial;

-- Ofertas con todas sus vacantes cubiertas quedan cerradas; las empresas suman sus practicantes
UPDATE o SET Activa = 0
FROM Bolsa.Oferta AS o
WHERE (SELECT COUNT(*) FROM Bolsa.Postulacion AS p WHERE p.OfertaId = o.OfertaId AND p.Estado = 'aceptado') >= o.Vacantes;

UPDATE e SET PracticantesHistoricos = x.Total
FROM Bolsa.Empresa AS e
JOIN (SELECT o.EmpresaId, COUNT(*) AS Total
      FROM Bolsa.Postulacion AS p JOIN Bolsa.Oferta AS o ON o.OfertaId = p.OfertaId
      WHERE p.Estado = 'aceptado' GROUP BY o.EmpresaId) AS x ON x.EmpresaId = e.EmpresaId;

DROP TABLE #Paso, #Ruta, #Candidato;

/* ---------------------------------------------------------------------
   Comunidad, guardados y novedades
   --------------------------------------------------------------------- */
-- Cada estudiante sigue al siguiente de su carrera (una cadena) y, a veces, a alguien de otra carrera
WITH Ordenados AS (
    SELECT UsuarioId, CarreraId, ROW_NUMBER() OVER (PARTITION BY CarreraId ORDER BY UsuarioId) AS rn
    FROM Academico.Usuario WHERE Rol IN ('estudiante', 'egresado')
),
Pares AS (
    SELECT a.UsuarioId AS De, b.UsuarioId AS A FROM Ordenados AS a
    JOIN Ordenados AS b ON b.CarreraId = a.CarreraId AND b.rn = a.rn + 1
    UNION
    SELECT b.UsuarioId, a.UsuarioId FROM Ordenados AS a
    JOIN Ordenados AS b ON b.CarreraId = a.CarreraId AND b.rn = a.rn + 1
    WHERE a.rn % 2 = 0
    UNION
    SELECT a.UsuarioId, b.UsuarioId FROM Ordenados AS a
    JOIN Ordenados AS b ON b.CarreraId <> a.CarreraId
    WHERE (a.UsuarioId * 7 + b.UsuarioId) % 13 = 0
)
INSERT INTO Academico.Conexion (DeUsuarioId, AUsuarioId, CreadoEn)
SELECT De, A, DATEADD(DAY, -(De + A) % 60, @Hoy) FROM Pares;

INSERT INTO Bolsa.OfertaGuardada (EstudianteId, OfertaId)
SELECT u.UsuarioId, oc.OfertaId
FROM Academico.Usuario AS u
JOIN Bolsa.OfertaCarrera AS oc ON oc.CarreraId = u.CarreraId
JOIN Bolsa.Oferta AS o ON o.OfertaId = oc.OfertaId
WHERE u.Rol IN ('estudiante', 'egresado') AND o.FechaLimite >= CAST(@Hoy AS DATE) AND (u.UsuarioId + o.OfertaId) % 2 = 0;

INSERT INTO Bolsa.Noticia (FechaEvento, Titulo, Cuerpo) VALUES
    (CAST(DATEADD(DAY, -20, @Hoy) AS DATE), N'Feria de prácticas 2026', N'Más de 15 empresas de la región en el campus.'),
    (CAST(DATEADD(DAY, -5, @Hoy) AS DATE),  N'Taller: cómo armar tu CV', N'Organizado por la Oficina de Empleabilidad.');

-- Resumen
SELECT 'Usuarios' AS Tabla, COUNT(*) AS Filas FROM Academico.Usuario
UNION ALL SELECT 'Empresas', COUNT(*) FROM Bolsa.Empresa
UNION ALL SELECT 'Ofertas', COUNT(*) FROM Bolsa.Oferta
UNION ALL SELECT 'Postulaciones', COUNT(*) FROM Bolsa.Postulacion
UNION ALL SELECT 'Historial', COUNT(*) FROM Auditoria.PostulacionHistorial;
GO
