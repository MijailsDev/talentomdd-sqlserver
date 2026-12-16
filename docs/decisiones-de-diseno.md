# Decisiones de diseño

## Tipos de datos

| Necesidad | Solución | Motivo |
|---|---|---|
| Identificar cada fila | `INT IDENTITY(1,1)` | Claves pequeñas y fáciles de leer |
| Roles, estados y tipos | `VARCHAR` + `CHECK (… IN (…))` | Solo se aceptan valores válidos |
| Textos en español | `NVARCHAR` | Guarda bien tildes y ñ |
| Listas que se filtran o cruzan | Tabla puente | Permiten `JOIN` y agrupaciones por carrera o habilidad |
| Listas que solo se muestran | `NVARCHAR(MAX)` + `CHECK (ISJSON(…) = 1)` | Evita tablas que nunca se consultarían por separado |
| Fechas | `DATETIME2(0)` + `SYSDATETIME()` | Precisión de segundos; la auditoría usa `DATETIME2(3)` |
| Latitud y longitud | `DECIMAL(9,6)` | Precisión fija de unos 10 cm |
| RUC | `CHAR(11)` + `CHECK` + `Bolsa.fn_RucValido` | Valida el formato y el dígito verificador |
| CV y fotos | Solo la ruta del archivo | Los archivos no hacen crecer la base |

## Seguridad

| Decisión | Motivo |
|---|---|
| Tres esquemas | Separan personas, negocio y auditoría, y permiten dar permisos por área |
| `GRANT` mínimo, `DENY` explícito y vistas | Nadie ve datos sensibles por accidente |
| Las operaciones críticas van por procedimientos | Las reglas no se pueden saltar. Todo pertenece a `dbo`, así que el procedimiento escribe aunque el rol tenga denegada la tabla |
| `SESSION_CONTEXT(N'UsuarioId')` | La auditoría sabe qué usuario del portal hizo el cambio, además del login de SQL Server |

## Lógica

| Decisión | Motivo |
|---|---|
| Reglas dentro del procedimiento, con `TRY…CATCH` y `ROLLBACK` | Si una falla, no queda nada a medias |
| Notificaciones en el procedimiento y no en un trigger | Van en la misma transacción visible |
| `AFTER` para el historial | Solo se registra lo que ya ocurrió |
| `INSTEAD OF DELETE` en las postulaciones | Hace una baja lógica (`retirado`) y conserva el historial |
| Cierre automático al cubrir la última vacante | Rechaza y avisa a los demás postulantes en la misma operación |
