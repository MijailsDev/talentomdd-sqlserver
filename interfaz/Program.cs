using TalentoMDD.Web;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddSingleton<Base>();
// Los nombres de columna llegan al navegador igual que en la base
builder.Services.ConfigureHttpJsonOptions(o => o.SerializerOptions.DictionaryKeyPolicy = null);
var app = builder.Build();

// Cualquier error se muestra como mensaje, no como página rota
app.Use(async (ctx, siguiente) =>
{
    try { await siguiente(); }
    catch (Exception ex) when (!ctx.Response.HasStarted && ex is not BadHttpRequestException)
    {
        ctx.Response.StatusCode = 500;
        await ctx.Response.WriteAsJsonAsync(new { error = ex.Message });
    }
});
app.UseDefaultFiles();
app.UseStaticFiles(new StaticFileOptions
{
    OnPrepareResponse = c => c.Context.Response.Headers.CacheControl = "no-cache"
});

const string Ofertas = """
    SELECT v.OfertaId, v.Empresa, v.Tipo, v.Titulo, v.Modalidad, v.CicloMinimo, v.SoloEgresados, v.Pago, v.Vacantes, v.FechaLimite,
           (SELECT STRING_AGG(c.Nombre, N', ') FROM Bolsa.OfertaCarrera AS oc
            JOIN Academico.Carrera AS c ON c.CarreraId = oc.CarreraId WHERE oc.OfertaId = v.OfertaId) AS Carreras
    FROM Bolsa.vOfertaPublica AS v ORDER BY v.Destacada DESC, v.FechaLimite, v.OfertaId;
    """;

/* ---------- Lecturas: cada pantalla usa los permisos de su rol ---------- */

app.MapGet("/api/estado", async (Base bd) =>
{
    var t = await bd.ConsultarAsync(null, """
        SELECT IIF(OBJECT_ID(N'Bolsa.usp_PostulantesDeEmpresa') IS NULL, 0, 1) AS Lista,
               (SELECT COUNT(*) FROM Bolsa.Postulacion) AS Postulaciones,
               (SELECT COUNT(*) FROM Auditoria.PostulacionHistorial) AS Historial;
        """);
    return new { servidor = bd.Servidor, baseDatos = bd.Nombre, datos = t[0][0] };
});

// Lista de personas para elegir con quién se entra (reemplaza a la pantalla de inicio de sesión)
app.MapGet("/api/personas", async (Base bd) => (await bd.ConsultarAsync(null, """
    SELECT u.UsuarioId, u.Rol, CONCAT(u.Nombres, N' ', u.Apellidos) AS Nombre, c.Nombre AS Carrera, u.Ciclo,
           IIF(u.CvRuta IS NULL, 0, 1) AS TieneCv, e.NombreCorto AS Empresa
    FROM Academico.Usuario AS u
    LEFT JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
    LEFT JOIN Bolsa.Empresa AS e ON e.PropietarioId = u.UsuarioId
    WHERE u.Activo = 1 AND (u.Rol <> 'empresa' OR e.EmpresaId IS NOT NULL)
      AND (u.Rol <> 'admin' OR u.Correo = N'empleabilidad.prueba@unamad.edu.pe')
    ORDER BY c.Nombre, u.Nombres, u.Apellidos, u.UsuarioId;
    """))[0]);

app.MapGet("/api/estudiante/{id:int}", async (int id, Base bd) =>
{
    var ofertas = await bd.ConsultarAsync("demo_estudiante", Ofertas);
    var mias = await bd.ConsultarAsync("demo_estudiante", "EXEC Bolsa.usp_MisPostulaciones @id;", ("id", id));
    var avisos = await bd.ConsultarAsync("demo_estudiante", "EXEC Bolsa.usp_MisNotificaciones @id;", ("id", id));
    return new { ofertas = ofertas[0], postulaciones = mias[0], historial = mias[1], avisos = avisos[0] };
});

app.MapGet("/api/docente", async (Base bd) => new
{
    ofertas = (await bd.ConsultarAsync("demo_docente", Ofertas))[0],
    directorio = (await bd.ConsultarAsync("demo_docente", """
        SELECT CONCAT(Nombres, N' ', Apellidos) AS Nombre, Rol, Carrera, Ciclo, Correo
        FROM Academico.vDirectorio WHERE Rol <> 'docente' ORDER BY Carrera, Nombres, Apellidos;
        """))[0]
});

app.MapGet("/api/empresa/{id:int}", async (int id, Base bd) =>
{
    var t = await bd.ConsultarAsync("demo_empresa", "EXEC Bolsa.usp_PostulantesDeEmpresa @id;", ("id", id));
    var avisos = await bd.ConsultarAsync("demo_empresa", "EXEC Bolsa.usp_MisNotificaciones @id;", ("id", id));
    return new { empresa = t[0].FirstOrDefault(), ofertas = t[1], postulantes = t[2], avisos = avisos[0] };
});

app.MapGet("/api/admin", async (Base bd) => (await bd.ConsultarAsync("demo_admin", """
    SELECT e.EmpresaId, e.NombreCorto, e.RazonSocial, e.Ruc, CAST(Bolsa.fn_RucValido(e.Ruc) AS INT) AS RucValido,
           e.Sector, e.RepNombre, e.Estado, e.NotaRevision,
           (SELECT COUNT(*) FROM Bolsa.Oferta AS o WHERE o.EmpresaId = e.EmpresaId AND o.Activa = 1) AS OfertasActivas
    FROM Bolsa.Empresa AS e
    ORDER BY CASE e.Estado WHEN 'pendiente' THEN 1 WHEN 'rechazada' THEN 2 ELSE 3 END, e.EmpresaId;
    """))[0]);

app.MapGet("/api/auditoria", async (Base bd) =>
{
    var t = await bd.ConsultarAsync("demo_auditor", """
        SELECT TOP (40) h.HistorialId, h.PostulacionId, o.Titulo, h.EstadoAnterior, h.EstadoNuevo, h.Nota, h.UsuarioAppId, h.UsuarioBD, h.FechaHora
        FROM Auditoria.PostulacionHistorial AS h
        JOIN Bolsa.Postulacion AS p ON p.PostulacionId = h.PostulacionId
        JOIN Bolsa.Oferta AS o ON o.OfertaId = p.OfertaId
        ORDER BY h.HistorialId DESC;
        SELECT TOP (40) h.HistorialId, h.EmpresaId, h.RazonSocialNueva AS Empresa, h.Accion, h.EstadoAnterior, h.EstadoNuevo, h.Nota, h.UsuarioAppId, h.UsuarioBD, h.FechaHora
        FROM Auditoria.EmpresaHistorial AS h ORDER BY h.HistorialId DESC;
        SELECT TOP (40) ErrorId, Procedimiento, NumeroError, Mensaje, Parametros, UsuarioAppId, UsuarioBD, FechaHora
        FROM Auditoria.ErrorTransaccion ORDER BY ErrorId DESC;
        """);
    return new { postulaciones = t[0], empresas = t[1], errores = t[2] };
});

app.MapGet("/api/reportes", async (Base bd) =>
{
    var t = await bd.ConsultarAsync("demo_admin", """
        WITH PorEmpresa AS (
            SELECT e.EmpresaId, e.NombreCorto, COUNT(p.PostulacionId) AS Postulaciones
            FROM Bolsa.Empresa AS e
            JOIN Bolsa.Oferta AS o ON o.EmpresaId = e.EmpresaId
            LEFT JOIN Bolsa.Postulacion AS p ON p.OfertaId = o.OfertaId
            WHERE e.Estado = 'verificada'
            GROUP BY e.EmpresaId, e.NombreCorto
        )
        SELECT RANK() OVER (ORDER BY Postulaciones DESC) AS Puesto, NombreCorto AS Empresa, Postulaciones,
               CAST(100.0 * Postulaciones / NULLIF(SUM(Postulaciones) OVER (), 0) AS DECIMAL(5,1)) AS Pct
        FROM PorEmpresa ORDER BY Puesto, Empresa;

        WITH PorMes AS (
            SELECT DATEFROMPARTS(YEAR(CreadoEn), MONTH(CreadoEn), 1) AS Mes, COUNT(*) AS Postulaciones
            FROM Bolsa.Postulacion GROUP BY DATEFROMPARTS(YEAR(CreadoEn), MONTH(CreadoEn), 1)
        )
        SELECT Mes, Postulaciones, SUM(Postulaciones) OVER (ORDER BY Mes ROWS UNBOUNDED PRECEDING) AS Acumulado
        FROM PorMes ORDER BY Mes;

        WITH Alcanzado AS (
            SELECT PostulacionId, MAX(CASE EstadoNuevo WHEN 'postulado' THEN 1 WHEN 'revision' THEN 2
                                                       WHEN 'entrevista' THEN 3 WHEN 'aceptado' THEN 4 ELSE 0 END) AS Nivel
            FROM Auditoria.PostulacionHistorial GROUP BY PostulacionId
        ),
        PorCarrera AS (
            SELECT c.Nombre AS Carrera, COUNT(*) AS Postularon,
                   SUM(IIF(a.Nivel >= 2, 1, 0)) AS Revision, SUM(IIF(a.Nivel >= 3, 1, 0)) AS Entrevista, SUM(IIF(a.Nivel = 4, 1, 0)) AS Aceptados
            FROM Alcanzado AS a
            JOIN Bolsa.Postulacion AS p ON p.PostulacionId = a.PostulacionId
            JOIN Academico.Usuario AS u ON u.UsuarioId = p.EstudianteId
            JOIN Academico.Carrera AS c ON c.CarreraId = u.CarreraId
            GROUP BY c.Nombre
        )
        SELECT DENSE_RANK() OVER (ORDER BY 1.0 * Aceptados / Postularon DESC) AS Puesto, Carrera, Postularon, Revision, Entrevista, Aceptados
        FROM PorCarrera ORDER BY Puesto, Carrera;

        WITH Pasos AS (
            SELECT PostulacionId, EstadoNuevo, FechaHora,
                   LAG(EstadoNuevo) OVER (PARTITION BY PostulacionId ORDER BY FechaHora, HistorialId) AS Previo,
                   LAG(FechaHora)   OVER (PARTITION BY PostulacionId ORDER BY FechaHora, HistorialId) AS FechaPrevia
            FROM Auditoria.PostulacionHistorial
        )
        SELECT CONCAT(Previo, N' → ', EstadoNuevo) AS Cambio, COUNT(*) AS Casos,
               CAST(AVG(DATEDIFF(HOUR, FechaPrevia, FechaHora) / 24.0) AS DECIMAL(6,1)) AS Dias
        FROM Pasos WHERE Previo IS NOT NULL
        GROUP BY Previo, EstadoNuevo ORDER BY Dias DESC;
        """);
    return new { empresas = t[0], meses = t[1], carreras = t[2], tiempos = t[3] };
});

/* ---------- Operaciones: llaman a los procedimientos almacenados ---------- */

app.MapPost("/api/postular", async (Accion a, Base bd) =>
{
    // El docente también puede intentarlo: SQL Server lo detiene con su DENY EXECUTE
    var usuario = a.Rol == "docente" ? "demo_docente" : "demo_estudiante";
    return await bd.OperarAsync(usuario, "EXEC Bolsa.usp_Postular @EstudianteId = @actor, @OfertaId = @objetivo;",
        $"EXEC Bolsa.usp_Postular\n     @EstudianteId = {a.ActorId},\n     @OfertaId = {a.ObjetivoId};",
        ("actor", a.ActorId), ("objetivo", a.ObjetivoId));
});

app.MapPost("/api/retirar", (Accion a, Base bd) => bd.OperarAsync("demo_estudiante",
    "EXEC Bolsa.usp_RetirarPostulacion @EstudianteId = @actor, @PostulacionId = @objetivo;",
    $"EXEC Bolsa.usp_RetirarPostulacion\n     @EstudianteId = {a.ActorId},\n     @PostulacionId = {a.ObjetivoId};",
    ("actor", a.ActorId), ("objetivo", a.ObjetivoId)));

app.MapPost("/api/cambiar-estado", (Accion a, Base bd) => bd.OperarAsync("demo_empresa",
    "EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @actor, @PostulacionId = @objetivo, @NuevoEstado = @estado, @Nota = @nota;",
    $"EXEC Bolsa.usp_CambiarEstadoPostulacion\n     @ActorId = {a.ActorId},\n     @PostulacionId = {a.ObjetivoId},\n     @NuevoEstado = '{a.Estado}',\n     @Nota = {Texto(a.Nota)};",
    ("actor", a.ActorId), ("objetivo", a.ObjetivoId), ("estado", a.Estado), ("nota", a.Nota)));

app.MapPost("/api/verificar", (Accion a, Base bd) => bd.OperarAsync("demo_admin",
    "EXEC Bolsa.usp_VerificarEmpresa @AdminId = @actor, @EmpresaId = @objetivo, @NuevoEstado = @estado, @Nota = @nota;",
    $"EXEC Bolsa.usp_VerificarEmpresa\n     @AdminId = {a.ActorId},\n     @EmpresaId = {a.ObjetivoId},\n     @NuevoEstado = '{a.Estado}',\n     @Nota = {Texto(a.Nota)};",
    ("actor", a.ActorId), ("objetivo", a.ObjetivoId), ("estado", a.Estado), ("nota", a.Nota)));

// Dos barreras sobre la auditoría: el permiso (auditor) y el trigger INSTEAD OF (hasta el dueño de la base)
app.MapPost("/api/alterar-auditoria", (Accion a, Base bd) =>
{
    const string sql = "DELETE FROM Auditoria.PostulacionHistorial WHERE HistorialId = @objetivo;";
    return bd.OperarAsync(a.Rol == "dueno" ? null : "demo_auditor", sql, sql.Replace("@objetivo", a.ObjetivoId.ToString()), ("objetivo", a.ObjetivoId));
});

app.MapPost("/api/permisos", async (Accion _, Base bd) =>
{
    (string Texto, string Sql)[] intentos =
    [
        ("Ver las ofertas publicadas", "SELECT TOP (1) Titulo FROM Bolsa.vOfertaPublica;"),
        ("Ver el RUC de las empresas", "SELECT TOP (1) Ruc FROM Bolsa.Empresa;"),
        ("Leer la tabla de postulaciones", "SELECT TOP (1) Estado FROM Bolsa.Postulacion;"),
        ("Leer la auditoría", "SELECT TOP (1) EstadoNuevo FROM Auditoria.PostulacionHistorial;"),
        ("Borrar la auditoría", "DELETE FROM Auditoria.PostulacionHistorial WHERE HistorialId = -1;"),
        ("Ver las contraseñas", "SELECT TOP (1) ClaveHash FROM Academico.Usuario;")
    ];
    string[] roles = ["estudiante", "docente", "empresa", "admin", "auditor"];
    var filas = new List<object>();
    foreach (var (texto, sql) in intentos)
    {
        var celdas = new List<object>();
        foreach (var rol in roles)
        {
            var error = await bd.ProbarAsync("demo_" + rol, sql);
            celdas.Add(new { rol, permitido = error is null, error = error?.Number, mensaje = error?.Message });
        }
        filas.Add(new { texto, sql, celdas });
    }
    return filas;
});

app.MapPost("/api/restaurar", async (Accion _, Base bd) => { await bd.RestaurarAsync(); return new { ok = true }; });

app.Run();

static string Texto(string? s) => string.IsNullOrWhiteSpace(s) ? "NULL" : $"N'{s.Replace("'", "''")}'";

record Accion(int ActorId = 0, int ObjetivoId = 0, string? Estado = null, string? Nota = null, string? Rol = null);
