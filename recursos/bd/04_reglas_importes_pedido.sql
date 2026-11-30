-- SQL Server. Ejecutar una vez en la base vidrieria antes de publicar la aplicación.
BEGIN TRY
    BEGIN TRANSACTION;
    IF OBJECT_ID(N'dbo.reglas_importes_pedido', N'U') IS NULL
    BEGIN
        CREATE TABLE dbo.reglas_importes_pedido (
            id_regla INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
            concepto VARCHAR(12) NOT NULL CHECK (concepto IN ('EXTRA', 'MANO_OBRA')),
            tipo VARCHAR(8) NOT NULL CHECK (tipo IN ('ALUMINIO', 'VIDRIO', 'VENTANA')),
            maximo_material DECIMAL(10,2) NOT NULL CHECK (maximo_material > 0),
            importe DECIMAL(10,2) NOT NULL CHECK (importe >= 0),
            version_fila ROWVERSION NOT NULL,
            CONSTRAINT uq_reglas_importes_pedido UNIQUE (concepto, tipo, maximo_material)
        );

        INSERT INTO dbo.reglas_importes_pedido (concepto, tipo, maximo_material, importe)
        SELECT c.concepto, t.tipo, t.maximo_material, t.importe
        FROM (VALUES ('EXTRA'), ('MANO_OBRA')) AS c(concepto)
        CROSS JOIN (VALUES ('ALUMINIO', 8, 5), ('VIDRIO', 10, 6), ('VENTANA', 10, 10))
            AS t(tipo, maximo_material, importe);
    END;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
