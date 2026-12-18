using System.Data;
using System.Diagnostics;
using System.Text.RegularExpressions;
using Microsoft.Data.SqlClient;

namespace TalentoMDD.Web;

using Fila = Dictionary<string, object?>;

/// <summary>Acceso a SQL Server. Toda consulta se ejecuta con los permisos del rol de la sesión.</summary>
public class Base(IConfiguration config, IWebHostEnvironment entorno)
{
    public string Servidor => config["Servidor"] ?? "localhost";
    public string Nombre => config["BaseDatos"] ?? "TalentoMDD";

    private string Cadena(string baseDatos) => new SqlConnectionStringBuilder
    {
        DataSource = Servidor,
        InitialCatalog = baseDatos,
        IntegratedSecurity = true,       // usa la sesión de Windows: no hay contraseñas en el proyecto
        TrustServerCertificate = true,
        ConnectTimeout = 8,
        ApplicationName = "TalentoMDD.Web"
    }.ConnectionString;

    /// <summary>Ejecuta SQL como uno de los usuarios demo_* (EXECUTE AS USER) y devuelve sus tablas.</summary>
    public async Task<List<List<Fila>>> ConsultarAsync(string? usuario, string sql, params (string, object?)[] parametros)
    {
        await using var con = new SqlConnection(Cadena(Nombre));
        await con.OpenAsync();
        return await ComoAsync(con, usuario, sql, parametros);
    }

    private static async Task<List<List<Fila>>> ComoAsync(SqlConnection con, string? usuario, string sql, (string, object?)[] parametros)
    {
        // El usuario nunca viene del navegador: lo fija el código de cada ruta
        if (usuario is not null) await EjecutarAsync(con, $"EXECUTE AS USER = '{usuario}';");
        try
        {
            await using var cmd = new SqlCommand(sql, con) { CommandTimeout = 60 };
            foreach (var (nombre, valor) in parametros) cmd.Parameters.AddWithValue(nombre, valor ?? DBNull.Value);
            await using var lector = await cmd.ExecuteReaderAsync();
            var tablas = new List<List<Fila>>();
            do
            {
                var filas = new List<Fila>();
                while (await lector.ReadAsync())
                {
                    var fila = new Fila();
                    for (var i = 0; i < lector.FieldCount; i++)
                        fila[lector.GetName(i)] = await lector.IsDBNullAsync(i) ? null : lector.GetValue(i);
                    filas.Add(fila);
                }
                if (lector.FieldCount > 0) tablas.Add(filas);
            } while (await lector.NextResultAsync());
            return tablas;
        }
        finally
        {
            if (usuario is not null && con.State == ConnectionState.Open) await EjecutarAsync(con, "REVERT;");
        }
    }

    private static async Task EjecutarAsync(SqlConnection con, string sql)
    {
        await using var cmd = new SqlCommand(sql, con) { CommandTimeout = 120 };
        await cmd.ExecuteNonQueryAsync();
    }

    /// <summary>
    /// Ejecuta una operación y cuenta qué pasó de verdad: confirma o deshace,
    /// y qué filas nuevas quedaron en cada tabla (comparando antes y después).
    /// </summary>
    public async Task<object> OperarAsync(string? usuario, string sql, string texto, params (string, object?)[] parametros)
    {
        await using var con = new SqlConnection(Cadena(Nombre));
        await con.OpenAsync();

        var antes = (await ComoAsync(con, null, """
            SELECT (SELECT ISNULL(MAX(PostulacionId), 0)  FROM Bolsa.Postulacion)              AS Postulacion,
                   (SELECT ISNULL(MAX(NotificacionId), 0) FROM Bolsa.Notificacion)             AS Notificacion,
                   (SELECT ISNULL(MAX(HistorialId), 0)    FROM Auditoria.PostulacionHistorial) AS Historial,
                   (SELECT ISNULL(MAX(HistorialId), 0)    FROM Auditoria.EmpresaHistorial)     AS Empresa,
                   (SELECT ISNULL(MAX(ErrorId), 0)        FROM Auditoria.ErrorTransaccion)     AS Error;
            """, []))[0][0];

        SqlException? error = null;
        var reloj = Stopwatch.StartNew();
        try { await ComoAsync(con, usuario, sql, parametros); }
        catch (SqlException ex) { error = ex; }
        reloj.Stop();

        var nuevas = await ComoAsync(con, null, """
            SELECT N'Bolsa.Postulacion' AS Tabla, CONCAT(N'Postulación n.º ', p.PostulacionId, N': ', o.Titulo) AS Detalle
            FROM Bolsa.Postulacion AS p JOIN Bolsa.Oferta AS o ON o.OfertaId = p.OfertaId
            WHERE p.PostulacionId > @Postulacion
            UNION ALL
            SELECT N'Auditoria.PostulacionHistorial',
                   CONCAT(N'N.º ', h.PostulacionId, N': ', ISNULL(h.EstadoAnterior + N' → ', N''), h.EstadoNuevo, N' · ' + NULLIF(h.Nota, N''))
            FROM Auditoria.PostulacionHistorial AS h WHERE h.HistorialId > @Historial
            UNION ALL
            SELECT N'Auditoria.EmpresaHistorial',
                   CONCAT(e.NombreCorto, N': ', h.EstadoAnterior + N' → ', h.EstadoNuevo)
            FROM Auditoria.EmpresaHistorial AS h JOIN Bolsa.Empresa AS e ON e.EmpresaId = h.EmpresaId
            WHERE h.HistorialId > @Empresa
            UNION ALL
            SELECT N'Bolsa.Notificacion', CONCAT(N'Para ', u.Nombres, N' ', u.Apellidos, N': ', n.Titulo)
            FROM Bolsa.Notificacion AS n JOIN Academico.Usuario AS u ON u.UsuarioId = n.UsuarioId
            WHERE n.NotificacionId > @Notificacion
            UNION ALL
            SELECT N'Auditoria.ErrorTransaccion', CONCAT(N'Error ', x.NumeroError, N' en ', x.Procedimiento)
            FROM Auditoria.ErrorTransaccion AS x WHERE x.ErrorId > @Error;
            """, antes.Select(a => (a.Key, a.Value)).ToArray());

        return new
        {
            usuario = usuario ?? "dbo",
            sql = texto,
            // 229 y 230 = permiso denegado: SQL Server ni siquiera deja empezar la operación
            resultado = error is null ? "commit" : error.Number is 229 or 230 ? "denegado" : "rollback",
            error = error?.Number,
            mensaje = error?.Message,
            ms = reloj.ElapsedMilliseconds,
            filas = nuevas[0]
        };
    }

    /// <summary>Prueba si un rol puede ejecutar una sentencia. Devuelve null si puede, o el error.</summary>
    public async Task<SqlException?> ProbarAsync(string usuario, string sql)
    {
        try { await ConsultarAsync(usuario, sql); return null; }
        catch (SqlException ex) { return ex; }
    }

    /// <summary>Borra la base y la vuelve a crear con los scripts de sql/ (sin las pruebas).</summary>
    public async Task RestaurarAsync()
    {
        var carpeta = Path.GetFullPath(Path.Combine(entorno.ContentRootPath, config["CarpetaSql"] ?? "../sql"));
        var archivos = Directory.GetFiles(carpeta, "*.sql").Order()
            .Where(a => !Path.GetFileName(a).StartsWith("07_") && !Path.GetFileName(a).StartsWith("08_")).ToList();
        if (archivos.Count == 0 || !Path.GetFileName(archivos[0]).StartsWith("00_"))
            throw new InvalidOperationException($"No se encontraron los scripts en {carpeta}");

        SqlConnection.ClearAllPools();
        await using var con = new SqlConnection(Cadena("master"));
        await con.OpenAsync();
        foreach (var archivo in archivos)
        {
            var texto = await File.ReadAllTextAsync(archivo);
            if (Nombre != "TalentoMDD")
                texto = Regex.Replace(texto, @"(\bUSE |\bDATABASE |\bDB_ID\(N')TalentoMDD\b", "$1" + Nombre);
            foreach (var lote in Regex.Split(texto, @"^\s*GO\s*$", RegexOptions.Multiline | RegexOptions.IgnoreCase))
                if (!string.IsNullOrWhiteSpace(lote)) await EjecutarAsync(con, lote);
        }
    }
}
