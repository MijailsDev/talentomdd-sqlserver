/* =====================================================================
   TalentoMDD · 00 · Crear la base de datos
   Borra la base si ya existe y la crea de nuevo (solo para desarrollo).
   ===================================================================== */
USE master;
GO

IF DB_ID(N'TalentoMDD') IS NOT NULL
BEGIN
    ALTER DATABASE TalentoMDD SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE TalentoMDD;
END
GO

CREATE DATABASE TalentoMDD COLLATE Modern_Spanish_CI_AS;
GO

-- Lecturas sin bloqueos para los reportes mientras hay transacciones de escritura
ALTER DATABASE TalentoMDD SET READ_COMMITTED_SNAPSHOT ON;
GO
