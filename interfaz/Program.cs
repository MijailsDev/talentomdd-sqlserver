using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.Data.SqlClient;
using TalentoMDD.Web;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddSingleton<Base>();
// Los nombres de columna llegan al navegador igual que en la base
builder.Services.ConfigureHttpJsonOptions(o => o.SerializerOptions.DictionaryKeyPolicy = null);

// La sesión va en una cookie cifrada que JavaScript no puede leer
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(o =>
{
    o.Cookie.Name = "sesion_" + (builder.Configuration["BaseDatos"] ?? "TalentoMDD");
    o.Cookie.HttpOnly = true;
    o.Cookie.SameSite = SameSiteMode.Strict;
    o.ExpireTimeSpan = TimeSpan.FromHours(2);
    o.Events.OnRedirectToLogin = c => Responder(c.HttpContext, 401, "Tu sesión terminó. Vuelve a entrar.");
    o.Events.OnRedirectToAccessDenied = c => Responder(c.HttpContext, 403, "Tu cuenta no tiene acceso a esta pantalla.");
});
// Todo pide sesión, salvo lo marcado con AllowAnonymous
builder.Services.AddAuthorization(o => o.FallbackPolicy = new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build());
var app = builder.Build();

// Cualquier error se muestra como mensaje, no como página rota
app.Use(async (ctx, siguiente) =>
{
    try { await siguiente(); }
    catch (Exception ex) when (!ctx.Response.HasStarted && ex is not BadHttpRequestException)
    {
        await Responder(ctx, 500, ex.Message);
    }
});
app.UseDefaultFiles();
app.UseStaticFiles(new StaticFileOptions
{
    OnPrepareResponse = c => c.Context.Response.Headers.CacheControl = "no-cache"
});
app.UseAuthentication();
app.UseAuthorization();

const string Ofertas = """
    SELECT v.OfertaId, v.Empresa, v.Tipo, v.Titulo, v.Modalidad, v.CicloMinimo, v.SoloEgresados, v.Pago, v.Vacantes, v.FechaLimite,
           (SELECT STRING_AGG(c.Nombre, N', ') FROM Bolsa.OfertaCarrera AS oc
            JOIN Academico.Carrera AS c ON c.CarreraId = oc.CarreraId WHERE oc.OfertaId = v.OfertaId) AS Carreras
    FROM Bolsa.vOfertaPublica AS v ORDER BY v.Destacada DESC, v.FechaLimite, v.OfertaId;
    """;

/* ---------- Sesión ---------- */

// La contraseña se comprueba dentro de SQL Server, con un usuario que solo puede hacer eso
app.MapPost("/api/entrar", async (Entrada e, Base bd, HttpContext ctx) =>
{
    Dictionary<string, object?> cuenta;
    try
    {
        cuenta = (await bd.ConsultarAsync("demo_acceso", "EXEC Academico.usp_IniciarSesion @correo, @clave;",
            ("correo", e.Correo?.Trim()), ("clave", e.Clave)))[0][0];
    }
    catch (SqlException ex) when (ex.Number is 50401 or 50402) { return Results.Json(new { error = ex.Message }, statusCode: 401); }

    var identidad = new ClaimsIdentity(
        [new(ClaimTypes.NameIdentifier, cuenta["UsuarioId"]!.ToString()!), new(ClaimTypes.Role, (string)cuenta["Rol"]!)],
        CookieAuthenticationDefaults.AuthenticationScheme);
    await ctx.SignInAsync(new ClaimsPrincipal(identidad));
    return Results.Json(cuenta);
}).AllowAnonymous();

app.MapPost("/api/salir", async (Entrada _, HttpContext ctx) => { await ctx.SignOutAsync(); return new { ok = true }; }).AllowAnonymous();

// Quién está dentro. Si la cuenta ya no existe, se desactivó o cambió de rol, la sesión se cierra
app.MapGet("/api/sesion", async (Base bd, HttpContext ctx) =>
{
    if (ctx.User.Identity?.IsAuthenticated != true) return Results.Json(new { cuenta = (object?)null });
    var cuenta = (await bd.ConsultarAsync("demo_acceso", "EXEC Academico.usp_MiCuenta @id;", ("id", Yo(ctx.User))))[0].FirstOrDefault();
    if (cuenta is null || !ctx.User.IsInRole((string)cuenta["Rol"]!)) { await ctx.SignOutAsync(); cuenta = null; }
    return Results.Json(new { cuenta });
}).AllowAnonymous();

// Cuentas ficticias para la demostración: salen de appsettings.json y, si se borran de ahí, no se muestran
app.MapGet("/api/cuentas", (IConfiguration config) => config.GetSection("CuentasDePrueba").Get<CuentaDePrueba[]>() ?? []).AllowAnonymous();

/* ---------- Lecturas: cada pantalla usa los permisos de su rol ---------- */

app.MapGet("/api/estado", async (Base bd) =>
{
    var t = await bd.ConsultarAsync(null, """
        SELECT IIF(OBJECT_ID(N'Bolsa.usp_PostulantesDeEmpresa') IS NULL OR OBJECT_ID(N'Academico.usp_IniciarSesion') IS NULL, 0, 1) AS Lista,
               (SELECT COUNT(*) FROM Bolsa.Postulacion) AS Postulaciones,
               (SELECT COUNT(*) FROM Auditoria.PostulacionHistorial) AS Historial;
        """);
    return new { servidor = bd.Servidor, baseDatos = bd.Nombre, datos = t[0][0] };
}).AllowAnonymous();

app.MapGet("/api/estudiante", async (ClaimsPrincipal quien, Base bd) =>
{
    var id = Yo(quien);
    var ofertas = await bd.ConsultarAsync("demo_estudiante", Ofertas);
    var mias = await bd.ConsultarAsync("demo_estudiante", "EXEC Bolsa.usp_MisPostulaciones @id;", ("id", id));
    var avisos = await bd.ConsultarAsync("demo_estudiante", "EXEC Bolsa.usp_MisNotificaciones @id;", ("id", id));
    return new { ofertas = ofertas[0], postulaciones = mias[0], historial = mias[1], avisos = avisos[0] };
}).RequireAuthorization(Solo("estudiante", "egresado"));

app.MapGet("/api/docente", async (Base bd) => new
{
    ofertas = (await bd.ConsultarAsync("demo_docente", Ofertas))[0],
    directorio = (await bd.ConsultarAsync("demo_docente", """
        SELECT CONCAT(Nombres, N' ', Apellidos) AS Nombre, Rol, Carrera, Ciclo, Correo
        FROM Academico.vDirectorio WHERE Rol <> 'docente' ORDER BY Carrera, Nombres, Apellidos;
        """))[0]
}).RequireAuthorization(Solo("docente"));

app.MapGet("/api/empresa", async (ClaimsPrincipal quien, Base bd) =>
{
    var id = Yo(quien);
    var t = await bd.ConsultarAsync("demo_empresa", "EXEC Bolsa.usp_PostulantesDeEmpresa @id;", ("id", id));
    var avisos = await bd.ConsultarAsync("demo_empresa", "EXEC Bolsa.usp_MisNotificaciones @id;", ("id", id));
    return new { empresa = t[0].FirstOrDefault(), ofertas = t[1], postulantes = t[2], avisos = avisos[0] };
}).RequireAuthorization(Solo("empresa"));

app.MapGet("/api/admin", async (Base bd) => (await bd.ConsultarAsync("demo_admin", """
    SELECT e.EmpresaId, e.NombreCorto, e.RazonSocial, e.Ruc, CAST(Bolsa.fn_RucValido(e.Ruc) AS INT) AS RucValido,
           e.Sector, e.RepNombre, e.Estado, e.NotaRevision,
           (SELECT COUNT(*) FROM Bolsa.Oferta AS o WHERE o.EmpresaId = e.EmpresaId AND o.Activa = 1) AS OfertasActivas
    FROM Bolsa.Empresa AS e
    ORDER BY CASE e.Estado WHEN 'pendiente' THEN 1 WHEN 'rechazada' THEN 2 ELSE 3 END, e.EmpresaId;
    """))[0]).RequireAuthorization(Solo("admin"));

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
}).RequireAuthorization(Solo("auditor"));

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
}).RequireAuthorization(Solo("admin"));

/* ---------- Operaciones: llaman a los procedimientos almacenados ---------- */

app.MapPost("/api/postular", async (Accion a, ClaimsPrincipal quien, Base bd) =>
{
    // El docente también puede intentarlo: SQL Server lo detiene con su DENY EXECUTE
    var usuario = quien.IsInRole("docente") ? "demo_docente" : "demo_estudiante";
    return await bd.OperarAsync(usuario, "EXEC Bolsa.usp_Postular @EstudianteId = @actor, @OfertaId = @objetivo;",
        $"EXEC Bolsa.usp_Postular\n     @EstudianteId = {Yo(quien)},\n     @OfertaId = {a.ObjetivoId};",
        ("actor", Yo(quien)), ("objetivo", a.ObjetivoId));
}).RequireAuthorization(Solo("estudiante", "egresado", "docente"));

app.MapPost("/api/retirar", (Accion a, ClaimsPrincipal quien, Base bd) => bd.OperarAsync("demo_estudiante",
    "EXEC Bolsa.usp_RetirarPostulacion @EstudianteId = @actor, @PostulacionId = @objetivo;",
    $"EXEC Bolsa.usp_RetirarPostulacion\n     @EstudianteId = {Yo(quien)},\n     @PostulacionId = {a.ObjetivoId};",
    ("actor", Yo(quien)), ("objetivo", a.ObjetivoId))).RequireAuthorization(Solo("estudiante", "egresado"));

app.MapPost("/api/cambiar-estado", (Accion a, ClaimsPrincipal quien, Base bd) => bd.OperarAsync("demo_empresa",
    "EXEC Bolsa.usp_CambiarEstadoPostulacion @ActorId = @actor, @PostulacionId = @objetivo, @NuevoEstado = @estado, @Nota = @nota;",
    $"EXEC Bolsa.usp_CambiarEstadoPostulacion\n     @ActorId = {Yo(quien)},\n     @PostulacionId = {a.ObjetivoId},\n     @NuevoEstado = '{a.Estado}',\n     @Nota = {Texto(a.Nota)};",
    ("actor", Yo(quien)), ("objetivo", a.ObjetivoId), ("estado", a.Estado), ("nota", a.Nota))).RequireAuthorization(Solo("empresa"));

app.MapPost("/api/verificar", (Accion a, ClaimsPrincipal quien, Base bd) => bd.OperarAsync("demo_admin",
    "EXEC Bolsa.usp_VerificarEmpresa @AdminId = @actor, @EmpresaId = @objetivo, @NuevoEstado = @estado, @Nota = @nota;",
    $"EXEC Bolsa.usp_VerificarEmpresa\n     @AdminId = {Yo(quien)},\n     @EmpresaId = {a.ObjetivoId},\n     @NuevoEstado = '{a.Estado}',\n     @Nota = {Texto(a.Nota)};",
    ("actor", Yo(quien)), ("objetivo", a.ObjetivoId), ("estado", a.Estado), ("nota", a.Nota))).RequireAuthorization(Solo("admin"));

// Dos barreras sobre la auditoría: el permiso (auditor) y el trigger INSTEAD OF (hasta el dueño de la base)
app.MapPost("/api/alterar-auditoria", (Accion a, Base bd) =>
{
    const string sql = "DELETE FROM Auditoria.PostulacionHistorial WHERE HistorialId = @objetivo;";
    return bd.OperarAsync(a.Rol == "dueno" ? null : "demo_auditor", sql, sql.Replace("@objetivo", a.ObjetivoId.ToString()), ("objetivo", a.ObjetivoId));
}).RequireAuthorization(Solo("auditor"));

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
}).RequireAuthorization(Solo("admin", "auditor"));

// Herramienta de la demostración: no pide sesión porque también sirve cuando la base aún no existe
app.MapPost("/api/restaurar", async (Accion _, Base bd, HttpContext ctx) =>
{
    await bd.RestaurarAsync();
    await ctx.SignOutAsync();
    return new { ok = true };
}).AllowAnonymous();

app.Run();

static string Texto(string? s) => string.IsNullOrWhiteSpace(s) ? "NULL" : $"N'{s.Replace("'", "''")}'";

static int Yo(ClaimsPrincipal quien) => int.Parse(quien.FindFirstValue(ClaimTypes.NameIdentifier)!);
static Action<AuthorizationPolicyBuilder> Solo(params string[] roles) => p => p.RequireRole(roles);
static Task Responder(HttpContext ctx, int codigo, string error)
{
    ctx.Response.StatusCode = codigo;
    return ctx.Response.WriteAsJsonAsync(new { error });
}

record Accion(int ObjetivoId = 0, string? Estado = null, string? Nota = null, string? Rol = null);
record Entrada(string? Correo = null, string? Clave = null);
record CuentaDePrueba(string Rol, string Nombre, string Detalle, string Correo, string Clave);
