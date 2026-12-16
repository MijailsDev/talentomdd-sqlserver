/* =====================================================================
   TalentoMDD · 01 · Esquemas (Fase 1)

   Academico  → personas y estructura universitaria: facultades, carreras,
                usuarios, habilidades y la red de la comunidad.
   Bolsa      → la bolsa de trabajo: empresas, ofertas, postulaciones,
                guardados, notificaciones y novedades.
   Auditoria  → rastro inmutable: historial de postulaciones, de empresas,
                de cambios de rol y errores de transacciones.

   Los tres esquemas pertenecen a dbo para que funcione el encadenamiento
   de propiedad (ownership chaining): los procedimientos y triggers pueden
   escribir en tablas que los roles tienen denegadas.
   ===================================================================== */
USE TalentoMDD;
GO

CREATE SCHEMA Academico AUTHORIZATION dbo;
GO
CREATE SCHEMA Bolsa AUTHORIZATION dbo;
GO
CREATE SCHEMA Auditoria AUTHORIZATION dbo;
GO
