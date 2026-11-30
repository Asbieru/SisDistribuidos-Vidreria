-- SQL Server. Ejecutar en una base existente para habilitar la página a los administradores.
BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @id_tipo INT;

    SELECT @id_tipo = id_tipo
    FROM dbo.tipo_permiso WITH (UPDLOCK, HOLDLOCK)
    WHERE codigo = N'REGLAS_IMPORTES_PEDIDO';

    IF @id_tipo IS NULL
    BEGIN
        INSERT INTO dbo.tipo_permiso (codigo, nombre, descripcion)
        VALUES (N'REGLAS_IMPORTES_PEDIDO', N'Importes recomendados para pedidos',
                N'Configurar las recomendaciones de extras y mano de obra');

        SET @id_tipo = CONVERT(INT, SCOPE_IDENTITY());
    END;

    IF NOT EXISTS (
        SELECT 1 FROM dbo.rol_permiso WHERE rol = N'ADMINISTRADOR' AND id_tipo = @id_tipo
    )
        INSERT INTO dbo.rol_permiso (rol, id_tipo) VALUES (N'ADMINISTRADOR', @id_tipo);

    -- Quienes no tienen permisos directos ya heredan los de su rol.
    INSERT INTO dbo.permiso (id_usuario, id_tipo)
    SELECT u.id_usuario, @id_tipo
    FROM dbo.usuarios AS u
    WHERE u.rol = N'ADMINISTRADOR'
      AND EXISTS (SELECT 1 FROM dbo.permiso AS p WHERE p.id_usuario = u.id_usuario)
      AND NOT EXISTS (
          SELECT 1 FROM dbo.permiso AS p WHERE p.id_usuario = u.id_usuario AND p.id_tipo = @id_tipo
      );

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
