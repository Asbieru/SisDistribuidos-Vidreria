-- ============================================================
-- Script UNICO y consolidado: Sistema para vidrieria
-- Motor: Microsoft SQL Server (T-SQL)
--
-- UNICO script de instalacion/migracion de la base de datos.
-- Incluye, integrados y en orden:
--   esquema base, modulo de inventario, datos de prueba,
--   modulo y ficha comercial de clientes, roles y permisos,
--   catalogo real de vidrios/aluminio, modelos de ventana,
--   modulo de proveedores y catalogo simulado de proveedores.
--
-- Orden de ejecucion:
--   1) Base de datos, TABLAS y migraciones
--   2) VISTAS, TIPOS y PROCEDIMIENTOS / FUNCIONES
--   3) INSERT de datos y catalogos
--   4) Modulo de proveedores y catalogo simulado
--
-- Es idempotente: se puede volver a ejecutar sin generar errores.
-- Version equivalente para PostgreSQL: 00_vidrieria_completo_postgresql.sql
-- ============================================================

IF DB_ID(N'vidrieria') IS NULL
BEGIN
    CREATE DATABASE vidrieria;
END
GO

USE vidrieria;
GO

-- ------------------------------------------------------------
-- Hora de Peru (UTC-5) para todas las fechas del sistema.
-- SYSDATETIME() devuelve la hora del SERVIDOR: en un hosting como somee.com
-- el servidor esta en otra zona horaria y las fechas quedaban adelantadas
-- (p. ej. el kardex no mostraba los movimientos de "hoy").
-- 'SA Pacific Standard Time' = Lima/Bogota, UTC-5, sin horario de verano.
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.fn_hora_peru', N'FN') IS NULL
    EXEC(N'CREATE FUNCTION dbo.fn_hora_peru() RETURNS DATETIME2 AS
BEGIN
    RETURN CONVERT(DATETIME2, SYSDATETIMEOFFSET() AT TIME ZONE ''SA Pacific Standard Time'');
END');
GO

-- ============================================================
-- 1) TABLAS
-- ============================================================

-- ------------------------------------------------------------
-- Usuarios y preferencias
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.usuarios', N'U') IS NULL
CREATE TABLE dbo.usuarios (
    id_usuario          INT IDENTITY(1,1) PRIMARY KEY,
    nombre              NVARCHAR(150) NOT NULL UNIQUE,
    correo              NVARCHAR(150) NOT NULL UNIQUE,
    contrasena          NVARCHAR(255) NOT NULL,
    pregunta_seguridad  NVARCHAR(255) NOT NULL,
    respuesta           NVARCHAR(255) NOT NULL,  -- hashear igual que la contrasena, no guardar en texto plano
    rol                 NVARCHAR(20) NOT NULL DEFAULT 'VENDEDOR'  -- VENDEDOR = Trabajador, ADMINISTRADOR = Jefe
        CHECK (rol IN ('VENDEDOR','ADMINISTRADOR')),
    activo              BIT NOT NULL DEFAULT 1,
    fecha_creacion      DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru()
);
GO

IF OBJECT_ID(N'dbo.usuario_preferencias', N'U') IS NULL
CREATE TABLE dbo.usuario_preferencias (
    id_usuario  INT PRIMARY KEY,
    tema        NVARCHAR(10) NOT NULL DEFAULT 'CLARO'
        CHECK (tema IN ('CLARO','OSCURO','AZULCLARO','AZULOSCURO')),
    fuente      NVARCHAR(50) NOT NULL DEFAULT 'Arial',
    CONSTRAINT fk_pref_usuario FOREIGN KEY (id_usuario)
        REFERENCES dbo.usuarios(id_usuario) ON DELETE CASCADE
);
GO

IF OBJECT_ID(N'dbo.tipos_mensaje', N'U') IS NULL
CREATE TABLE dbo.tipos_mensaje (
    id_mensaje   INT IDENTITY(1,1) PRIMARY KEY,
    codigo       NVARCHAR(50)  NOT NULL UNIQUE,
    titulo       NVARCHAR(255) NOT NULL,
    texto        NVARCHAR(255)
);
GO

IF OBJECT_ID(N'dbo.usuario_mensajes_descartados', N'U') IS NULL
CREATE TABLE dbo.usuario_mensajes_descartados (
    id_usuario      INT NOT NULL,
    id_mensaje      INT NOT NULL,
    fecha_descarte  DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru(),
    CONSTRAINT pk_usuario_mensaje PRIMARY KEY (id_usuario, id_mensaje),
    CONSTRAINT fk_desc_usuario FOREIGN KEY (id_usuario)
        REFERENCES dbo.usuarios(id_usuario) ON DELETE CASCADE,
    CONSTRAINT fk_desc_mensaje FOREIGN KEY (id_mensaje)
        REFERENCES dbo.tipos_mensaje(id_mensaje) ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------
-- Roles y permisos
--   tipo_permiso : lista de permisos del sistema (cada uno habilita opciones del menú)
--   rol_permiso  : permisos que recibe por defecto cada rol (plantilla)
--   permiso      : permisos que tiene realmente cada usuario
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.tipo_permiso', N'U') IS NULL
CREATE TABLE dbo.tipo_permiso (
    id_tipo      INT IDENTITY(1,1) PRIMARY KEY,
    codigo       NVARCHAR(30)  NOT NULL UNIQUE,   -- lo usa el código del menú (USUARIOS, CLIENTES...)
    nombre       NVARCHAR(100) NOT NULL,
    descripcion  NVARCHAR(255) NULL
);
GO

IF OBJECT_ID(N'dbo.rol_permiso', N'U') IS NULL
CREATE TABLE dbo.rol_permiso (
    rol      NVARCHAR(20) NOT NULL
        CONSTRAINT ck_rol_permiso_rol CHECK (rol IN ('VENDEDOR','ADMINISTRADOR')),
    id_tipo  INT NOT NULL,
    CONSTRAINT pk_rol_permiso PRIMARY KEY (rol, id_tipo),
    CONSTRAINT fk_rolper_tipo FOREIGN KEY (id_tipo)
        REFERENCES dbo.tipo_permiso(id_tipo) ON DELETE CASCADE
);
GO

IF OBJECT_ID(N'dbo.permiso', N'U') IS NULL
CREATE TABLE dbo.permiso (
    id_usuario  INT NOT NULL,
    id_tipo     INT NOT NULL,
    CONSTRAINT pk_permiso PRIMARY KEY (id_usuario, id_tipo),
    CONSTRAINT fk_permiso_usuario FOREIGN KEY (id_usuario)
        REFERENCES dbo.usuarios(id_usuario) ON DELETE CASCADE,
    CONSTRAINT fk_permiso_tipo FOREIGN KEY (id_tipo)
        REFERENCES dbo.tipo_permiso(id_tipo) ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------
-- Clientes
-- (la columna version_cliente viene del modulo de clientes)
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.clientes', N'U') IS NULL
CREATE TABLE dbo.clientes (
    id_cliente        INT IDENTITY(1,1) PRIMARY KEY,
    nombre            NVARCHAR(150) NOT NULL,
    documento         NVARCHAR(20),
    telefono          NVARCHAR(20),
    direccion         NVARCHAR(255),
    version_cliente   ROWVERSION NOT NULL
);
GO

-- ------------------------------------------------------------
-- Catalogo de productos (familia / variante / caracteristicas)
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.productos', N'U') IS NULL
CREATE TABLE dbo.productos (
    id_producto  INT IDENTITY(1,1) PRIMARY KEY,
    categoria    NVARCHAR(20) NOT NULL,  -- VIDRIO, ALUMINIO, ACCESORIO, TORNILLO, TARUGO
    tipo         NVARCHAR(50) NOT NULL,  -- transparente, catedral, espejo, u13, u21, triangulo...
    color        NVARCHAR(30),           -- principalmente aluminio: negro, normal, madera...
    nombre       NVARCHAR(150) NOT NULL,
    descripcion  NVARCHAR(255),
    imagen_url   NVARCHAR(255),
    activo       BIT NOT NULL DEFAULT 1
);
GO

IF OBJECT_ID(N'dbo.caracteristicas', N'U') IS NULL
CREATE TABLE dbo.caracteristicas (
    id_caracteristica  INT IDENTITY(1,1) PRIMARY KEY,
    espesor_cm         DECIMAL(6,2),  -- vidrio
    medida_cm          DECIMAL(6,2)   -- tornillo / tarugo
);
GO

-- stock_minimo y la validacion de unidad_costo vienen del modulo de inventario
IF OBJECT_ID(N'dbo.producto_variante', N'U') IS NULL
CREATE TABLE dbo.producto_variante (
    id_variante        INT IDENTITY(1,1) PRIMARY KEY,
    id_producto        INT NOT NULL,
    id_caracteristica  INT NOT NULL,
    unidad_costo       NVARCHAR(10) NOT NULL,  -- CM2, CM_LINEAL, CAJA, PIE2, UNIDAD
    precio_unitario    DECIMAL(10,3) NOT NULL,
    stock_minimo       INT NOT NULL CONSTRAINT df_variante_stock_minimo DEFAULT 0,
    CONSTRAINT uq_variante UNIQUE (id_producto, id_caracteristica),
    CONSTRAINT ck_variante_unidad_costo CHECK (unidad_costo IN ('CM2','CM_LINEAL','CAJA','PIE2','UNIDAD')),
    CONSTRAINT fk_var_producto FOREIGN KEY (id_producto)
        REFERENCES dbo.productos(id_producto) ON DELETE NO ACTION,
    CONSTRAINT fk_var_caract FOREIGN KEY (id_caracteristica)
        REFERENCES dbo.caracteristicas(id_caracteristica) ON DELETE NO ACTION
);
GO

-- Si la tabla ya existia de una corrida anterior (sin PIE2 o sin UNIDAD), se actualiza el CHECK
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'ck_variante_unidad_costo')
   AND NOT EXISTS (
       SELECT 1 FROM sys.check_constraints
       WHERE name = 'ck_variante_unidad_costo' AND definition LIKE '%''UNIDAD''%'
   )
BEGIN
    ALTER TABLE dbo.producto_variante DROP CONSTRAINT ck_variante_unidad_costo;
    ALTER TABLE dbo.producto_variante ADD CONSTRAINT ck_variante_unidad_costo
        CHECK (unidad_costo IN ('CM2','CM_LINEAL','CAJA','PIE2','UNIDAD'));
END
GO

-- ------------------------------------------------------------
-- Pedidos (se crean antes de compras porque compras los referencia)
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.pedidos', N'U') IS NULL
CREATE TABLE dbo.pedidos (
    id_pedido   INT IDENTITY(1,1) PRIMARY KEY,
    id_cliente  INT NOT NULL,
    id_usuario  INT NOT NULL,
    fecha       DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru(),
    estado      NVARCHAR(15) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE','PAGADO','PARCIAL','CANCELADO')),
    total       DECIMAL(10,2) NOT NULL DEFAULT 0,
    fecha_termino DATETIME2 NULL,   -- cuando se entrego / se instalo el pedido (independiente del pago)
    CONSTRAINT fk_pedido_cliente FOREIGN KEY (id_cliente)
        REFERENCES dbo.clientes(id_cliente) ON DELETE NO ACTION,
    CONSTRAINT fk_pedido_usuario FOREIGN KEY (id_usuario)
        REFERENCES dbo.usuarios(id_usuario) ON DELETE NO ACTION
);
GO

-- Bases anteriores: agrega la fecha de culminacion (entrega/instalacion) del pedido
IF COL_LENGTH('dbo.pedidos','fecha_termino') IS NULL
    ALTER TABLE dbo.pedidos ADD fecha_termino DATETIME2 NULL;
GO

-- ------------------------------------------------------------
-- Compras (entrada de material)
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.compras', N'U') IS NULL
CREATE TABLE dbo.compras (
    id_compra        INT IDENTITY(1,1) PRIMARY KEY,
    proveedor        NVARCHAR(150) NOT NULL,
    fecha            DATE NOT NULL,
    total            DECIMAL(12,3) NOT NULL DEFAULT 0,
    motivo           NVARCHAR(20) NOT NULL DEFAULT 'REPOSICION'
        CHECK (motivo IN ('REPOSICION','REEMPLAZO_DEFECTO')),
    id_pedido_origen INT NULL,  -- si motivo = REEMPLAZO_DEFECTO: que pedido genero la necesidad de comprar
    CONSTRAINT fk_compra_pedido_origen FOREIGN KEY (id_pedido_origen)
        REFERENCES dbo.pedidos(id_pedido) ON DELETE NO ACTION
);
GO

IF OBJECT_ID(N'dbo.compra_detalle', N'U') IS NULL
CREATE TABLE dbo.compra_detalle (
    id_compra_detalle  INT IDENTITY(1,1) PRIMARY KEY,
    id_compra          INT NOT NULL,
    id_variante        INT NOT NULL,
    cantidad           DECIMAL(12,3) NOT NULL,
    costo_unitario     DECIMAL(12,3) NOT NULL,  -- snapshot del costo al momento de comprar
    subtotal           DECIMAL(12,3) NOT NULL,
    piezas             INT NOT NULL CONSTRAINT df_cdet_piezas DEFAULT 1,  -- cuantas piezas identicas; cajas/unidad = cantidad
    ancho_cm           DECIMAL(9,3) NULL,  -- medida de UNA pieza (vidrio)
    alto_cm            DECIMAL(9,3) NULL,
    largo_cm           DECIMAL(9,3) NULL,  -- aluminio
    CONSTRAINT fk_cdet_compra FOREIGN KEY (id_compra)
        REFERENCES dbo.compras(id_compra) ON DELETE CASCADE,
    CONSTRAINT fk_cdet_variante FOREIGN KEY (id_variante)
        REFERENCES dbo.producto_variante(id_variante) ON DELETE NO ACTION
);
GO

-- ------------------------------------------------------------
-- Inventario: piezas (vidrio/aluminio) y cajas (tornillo/tarugo)
-- Los CHECK de origen y medidas vienen del modulo de inventario
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.inventario_piezas', N'U') IS NULL
CREATE TABLE dbo.inventario_piezas (
    id_pieza           INT IDENTITY(1,1) PRIMARY KEY,
    id_variante        INT NOT NULL,
    id_pieza_origen    INT NULL,               -- referencia a la pieza de la que salio (retazo)
    id_compra_detalle  INT NULL,               -- de que compra provino (si origen = COMPRA)
    ancho_cm           DECIMAL(9,3),           -- vidrio
    alto_cm            DECIMAL(9,3),           -- vidrio
    largo_cm           DECIMAL(9,3),           -- aluminio
    estado             NVARCHAR(15) NOT NULL DEFAULT 'DISPONIBLE'
        CONSTRAINT ck_pieza_estado CHECK (estado IN ('DISPONIBLE','RESERVADA','VENDIDA','CONSUMIDA','DEFECTUOSA')),
    origen             NVARCHAR(10) NOT NULL
        CONSTRAINT ck_pieza_origen CHECK (origen IN ('COMPRA','RETAZO','INICIAL')),
    fecha_ingreso      DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru(),
    CONSTRAINT ck_pieza_medidas CHECK (
        (ancho_cm > 0 AND alto_cm > 0 AND largo_cm IS NULL)
     OR (largo_cm > 0 AND ancho_cm IS NULL AND alto_cm IS NULL)
    ),
    CONSTRAINT fk_pieza_variante FOREIGN KEY (id_variante)
        REFERENCES dbo.producto_variante(id_variante) ON DELETE NO ACTION,
    CONSTRAINT fk_pieza_origen FOREIGN KEY (id_pieza_origen)
        REFERENCES dbo.inventario_piezas(id_pieza) ON DELETE NO ACTION,
    CONSTRAINT fk_pieza_compra_detalle FOREIGN KEY (id_compra_detalle)
        REFERENCES dbo.compra_detalle(id_compra_detalle) ON DELETE SET NULL
);
GO

IF OBJECT_ID(N'dbo.inventario_cajas', N'U') IS NULL
CREATE TABLE dbo.inventario_cajas (
    id_variante   INT PRIMARY KEY,
    stock_cajas   INT NOT NULL DEFAULT 0,
    CONSTRAINT ck_cajas_stock_no_negativo CHECK (stock_cajas >= 0),
    CONSTRAINT fk_cajas_variante FOREIGN KEY (id_variante)
        REFERENCES dbo.producto_variante(id_variante) ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------
-- Items del pedido: agrupa los materiales de un mismo objeto
-- (una ventana, una mampara, un vidrio suelto, una caja de tornillos)
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.pedido_item', N'U') IS NULL
CREATE TABLE dbo.pedido_item (
    id_item      INT IDENTITY(1,1) PRIMARY KEY,
    id_pedido    INT NOT NULL,
    tipo         NVARCHAR(15) NOT NULL
        CONSTRAINT ck_item_tipo CHECK (tipo IN ('CAJA','VIDRIO_SUELTO','VENTANA','MAMPARA', 'ALUMINIO')),
    descripcion  NVARCHAR(255) NULL,
    cantidad     INT NOT NULL DEFAULT 1
        CONSTRAINT ck_item_cantidad CHECK (cantidad > 0),
    estado       NVARCHAR(15) NOT NULL DEFAULT 'PENDIENTE'
        CONSTRAINT ck_item_estado CHECK (estado IN ('PENDIENTE','EN_PROCESO','COMPLETADO','CANCELADO')),
    subtotal     DECIMAL(10,2) NOT NULL DEFAULT 0,
    precio_materiales DECIMAL(10,2) NULL,   -- suma de los pedido_detalle (vidrio + aluminio + tornillos)
    costo_extra       DECIMAL(10,2) NOT NULL DEFAULT 0,  -- importe final editable, con sugerencia según las reglas del pedido
    mano_obra         DECIMAL(10,2) NOT NULL DEFAULT 0,  -- importe final editable, con sugerencia según las reglas del pedido
    total             DECIMAL(10,2) NULL,
    CONSTRAINT fk_item_pedido FOREIGN KEY (id_pedido)
        REFERENCES dbo.pedidos(id_pedido) ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------
-- Detalle de pedidos
-- ------------------------------------------------------------
IF COL_LENGTH('dbo.pedido_item','precio_materiales') IS NULL
    ALTER TABLE dbo.pedido_item ADD precio_materiales DECIMAL(10,2) NULL;
IF COL_LENGTH('dbo.pedido_item','costo_extra') IS NULL
    ALTER TABLE dbo.pedido_item ADD costo_extra DECIMAL(10,2) NOT NULL DEFAULT 0;
IF COL_LENGTH('dbo.pedido_item','mano_obra') IS NULL
    ALTER TABLE dbo.pedido_item ADD mano_obra DECIMAL(10,2) NOT NULL DEFAULT 0;
IF COL_LENGTH('dbo.pedido_item','total') IS NULL
    ALTER TABLE dbo.pedido_item ADD total DECIMAL(10,2) NULL;
-- Modelo de ventana que genero el item (NULL si no aplica: vidrio suelto, aluminio, etc.)
IF COL_LENGTH('dbo.pedido_item','id_modelo') IS NULL
    ALTER TABLE dbo.pedido_item ADD id_modelo INT NULL;
GO

IF OBJECT_ID(N'dbo.pedido_detalle', N'U') IS NULL
CREATE TABLE dbo.pedido_detalle (
    id_detalle                INT IDENTITY(1,1) PRIMARY KEY,
    id_item                   INT NOT NULL,
    id_variante               INT NOT NULL,
    id_pieza                  INT NULL,        -- pieza usada o resultante del corte; NULL si accion = COMPRA_NUEVA y aun no llega
    id_compra_detalle         INT NULL,        -- si accion = COMPRA_NUEVA: que compra termino resolviendo esta linea
    accion                    NVARCHAR(15) NOT NULL
        CONSTRAINT ck_det_accion CHECK (accion IN ('USA_EXISTENTE','CORTA_PIEZA','COMPRA_NUEVA')),
    estado                    NVARCHAR(15) NOT NULL DEFAULT 'ACTIVO'
        CONSTRAINT ck_det_estado CHECK (estado IN ('ACTIVO','REEMPLAZADO','CANCELADO')),
    id_detalle_origen         INT NULL,        -- si esta linea reemplaza a otra (cambio de material, accidente)
    cantidad_cajas            INT NULL,        -- tornillo/tarugo
    ancho_cm                  DECIMAL(8,2),    -- medida real cortada o necesaria
    alto_cm                   DECIMAL(8,2),
    largo_cm                  DECIMAL(8,2),
    precio_unitario_aplicado  DECIMAL(10,2) NOT NULL,
    subtotal                  DECIMAL(10,2) NOT NULL,
    CONSTRAINT fk_det_item FOREIGN KEY (id_item)
        REFERENCES dbo.pedido_item(id_item) ON DELETE CASCADE,
    CONSTRAINT fk_det_variante FOREIGN KEY (id_variante)
        REFERENCES dbo.producto_variante(id_variante) ON DELETE NO ACTION,
    CONSTRAINT fk_det_pieza FOREIGN KEY (id_pieza)
        REFERENCES dbo.inventario_piezas(id_pieza) ON DELETE SET NULL,
    CONSTRAINT fk_det_compra_detalle FOREIGN KEY (id_compra_detalle)
        REFERENCES dbo.compra_detalle(id_compra_detalle) ON DELETE SET NULL,
    CONSTRAINT fk_det_origen FOREIGN KEY (id_detalle_origen)
        REFERENCES dbo.pedido_detalle(id_detalle) ON DELETE NO ACTION
);
GO

-- Actualizar bases anteriores que aun no tienen detalles registrados.
-- Si hay detalles antiguos, se conservan y se solicita una migracion explicita.
IF COL_LENGTH('dbo.pedido_detalle','id_item') IS NULL
BEGIN
    IF EXISTS (SELECT 1 FROM dbo.pedido_detalle)
        THROW 50200, 'Hay detalles de pedidos con el esquema anterior. Migrelos antes de actualizar; no se borraron datos.', 1;
    ALTER TABLE dbo.pedido_detalle ADD id_item INT NOT NULL;
END;
IF COL_LENGTH('dbo.pedido_detalle','id_pedido') IS NOT NULL
BEGIN
    EXEC(N'IF EXISTS (SELECT 1 FROM dbo.pedido_detalle WHERE id_pedido IS NOT NULL)
        THROW 50200, ''Hay detalles de pedidos con el esquema anterior. Migrelos antes de actualizar; no se borraron datos.'', 1;');
    IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE parent_object_id = OBJECT_ID('dbo.pedido_detalle') AND name = 'fk_det_pedido')
        ALTER TABLE dbo.pedido_detalle DROP CONSTRAINT fk_det_pedido;
    EXEC(N'ALTER TABLE dbo.pedido_detalle ALTER COLUMN id_pedido INT NULL;');
END;
IF COL_LENGTH('dbo.pedido_detalle','id_compra_detalle') IS NULL
    ALTER TABLE dbo.pedido_detalle ADD id_compra_detalle INT NULL;
IF COL_LENGTH('dbo.pedido_detalle','accion') IS NULL
    ALTER TABLE dbo.pedido_detalle ADD accion NVARCHAR(15) NOT NULL DEFAULT 'COMPRA_NUEVA';
IF COL_LENGTH('dbo.pedido_detalle','estado') IS NULL
    ALTER TABLE dbo.pedido_detalle ADD estado NVARCHAR(15) NOT NULL DEFAULT 'ACTIVO';
IF COL_LENGTH('dbo.pedido_detalle','id_detalle_origen') IS NULL
    ALTER TABLE dbo.pedido_detalle ADD id_detalle_origen INT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE parent_object_id = OBJECT_ID('dbo.pedido_detalle') AND name = 'fk_det_item')
    ALTER TABLE dbo.pedido_detalle ADD CONSTRAINT fk_det_item FOREIGN KEY (id_item) REFERENCES dbo.pedido_item(id_item) ON DELETE CASCADE;
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE parent_object_id = OBJECT_ID('dbo.pedido_detalle') AND name = 'fk_det_compra_detalle')
    ALTER TABLE dbo.pedido_detalle ADD CONSTRAINT fk_det_compra_detalle FOREIGN KEY (id_compra_detalle) REFERENCES dbo.compra_detalle(id_compra_detalle) ON DELETE SET NULL;
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE parent_object_id = OBJECT_ID('dbo.pedido_detalle') AND name = 'fk_det_origen')
    ALTER TABLE dbo.pedido_detalle ADD CONSTRAINT fk_det_origen FOREIGN KEY (id_detalle_origen) REFERENCES dbo.pedido_detalle(id_detalle) ON DELETE NO ACTION;
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.pedido_detalle') AND name = 'ck_det_accion')
    ALTER TABLE dbo.pedido_detalle ADD CONSTRAINT ck_det_accion CHECK (accion IN ('USA_EXISTENTE','CORTA_PIEZA','COMPRA_NUEVA'));
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.pedido_detalle') AND name = 'ck_det_estado')
    ALTER TABLE dbo.pedido_detalle ADD CONSTRAINT ck_det_estado CHECK (estado IN ('ACTIVO','REEMPLAZADO','CANCELADO'));
GO

IF OBJECT_ID(N'dbo.pedido_detalle_medida', N'U') IS NULL
CREATE TABLE dbo.pedido_detalle_medida (
    id_medida   INT IDENTITY(1,1) PRIMARY KEY,
    id_detalle  INT NOT NULL,
    etiqueta    NVARCHAR(30) NOT NULL,   -- ANCHO_SUP, ANCHO_INF, ALTO_IZQ, ALTO_DER, etc.
    valor_cm    DECIMAL(8,2) NOT NULL,
    CONSTRAINT fk_medida_detalle FOREIGN KEY (id_detalle)
        REFERENCES dbo.pedido_detalle(id_detalle) ON DELETE CASCADE
);
GO

-- Reglas de Extras y Mano de obra por precio de materiales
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
GO

-- ------------------------------------------------------------
-- Tarifas sugeridas de costo extra de una ventana (aluminio/silicona) por
-- rango de perimetro. Solo sirve para PRECARGAR el campo "Extras" en el
-- formulario; el monto final que se cobra queda editable y se guarda en
-- pedido_item.costo_extra, no se vuelve a leer de aqui.
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.tarifas_ventana', N'U') IS NULL
CREATE TABLE dbo.tarifas_ventana (
    id_tarifa         INT IDENTITY(1,1) PRIMARY KEY,
    perimetro_min_cm  DECIMAL(10,2) NOT NULL,
    perimetro_max_cm  DECIMAL(10,2) NOT NULL,
    costo_aluminio    DECIMAL(10,2) NOT NULL,
    costo_silicona    DECIMAL(10,2) NOT NULL,
    CONSTRAINT ck_tarifa_rango CHECK (perimetro_max_cm > perimetro_min_cm)
);
GO

INSERT INTO tarifas_ventana (perimetro_min_cm, perimetro_max_cm, costo_aluminio, costo_silicona)
VALUES (0, 300, 15, 5),
       (300.01, 480, 30, 10),
       (480.01, 700, 45, 15),
       (700.01, 99999, 60, 20);
GO

-- ------------------------------------------------------------
-- Modelos de ventana (data-driven). Describen, por modelo, las
-- variables calculadas, los materiales/vidrios que lleva y sus
-- validaciones. frmRegistrarPedido los evalua en tiempo de ejecucion;
-- el mantenimiento (CRUD) se hara desde un formulario aparte.
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.modelos_ventana', N'U') IS NULL
CREATE TABLE dbo.modelos_ventana (
    id_modelo   INT IDENTITY(1,1) PRIMARY KEY,
    nombre      NVARCHAR(100) NOT NULL,
    descripcion NVARCHAR(255) NULL,
    orden       INT NOT NULL DEFAULT 0,
    activo      BIT NOT NULL DEFAULT 1,
    CONSTRAINT uq_mv_nombre UNIQUE (nombre)
);
GO

IF OBJECT_ID(N'dbo.modelo_ventana_variable', N'U') IS NULL
CREATE TABLE dbo.modelo_ventana_variable (
    id_variable INT IDENTITY(1,1) PRIMARY KEY,
    id_modelo   INT NOT NULL,
    orden       INT NOT NULL DEFAULT 0,
    nombre      NVARCHAR(40) NOT NULL,
    formula     NVARCHAR(300) NOT NULL,
    CONSTRAINT fk_mv_var_modelo FOREIGN KEY (id_modelo)
        REFERENCES dbo.modelos_ventana(id_modelo) ON DELETE CASCADE,
    CONSTRAINT uq_mv_var UNIQUE (id_modelo, nombre)
);
GO

IF OBJECT_ID(N'dbo.modelo_ventana_componente', N'U') IS NULL
CREATE TABLE dbo.modelo_ventana_componente (
    id_componente INT IDENTITY(1,1) PRIMARY KEY,
    id_modelo     INT NOT NULL,
    orden         INT NOT NULL DEFAULT 0,
    categoria     NVARCHAR(20) NOT NULL,
    tipo          NVARCHAR(50) NULL,
    rol_color     NVARCHAR(20) NOT NULL DEFAULT 'MATERIAL',
    tipo_medida   NVARCHAR(10) NOT NULL,   -- LARGO / CANTIDAD / VIDRIO
    expr_largo    NVARCHAR(300) NULL,
    expr_cantidad NVARCHAR(300) NULL,
    expr_ancho    NVARCHAR(300) NULL,
    expr_alto     NVARCHAR(300) NULL,
    condicion     NVARCHAR(300) NULL,
    CONSTRAINT fk_mv_comp_modelo FOREIGN KEY (id_modelo)
        REFERENCES dbo.modelos_ventana(id_modelo) ON DELETE CASCADE
);
GO

IF OBJECT_ID(N'dbo.modelo_ventana_validacion', N'U') IS NULL
CREATE TABLE dbo.modelo_ventana_validacion (
    id_validacion INT IDENTITY(1,1) PRIMARY KEY,
    id_modelo     INT NOT NULL,
    condicion     NVARCHAR(300) NOT NULL,
    mensaje       NVARCHAR(255) NOT NULL,
    CONSTRAINT fk_mv_val_modelo FOREIGN KEY (id_modelo)
        REFERENCES dbo.modelos_ventana(id_modelo) ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------
-- Kardex: historial de TODO lo que entra, sale o cambia en el inventario
-- (tabla del modulo de inventario)
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.movimientos_inventario', N'U') IS NULL
CREATE TABLE dbo.movimientos_inventario (
    id_movimiento      INT IDENTITY(1,1) PRIMARY KEY,
    fecha              DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru(),
    id_variante        INT NOT NULL,
    id_pieza           INT NULL,               -- vidrio/aluminio: pieza afectada
    tipo               NVARCHAR(10) NOT NULL   -- ENTRADA suma, SALIDA resta, AJUSTE corrige, ESTADO solo cambia estado
        CHECK (tipo IN ('ENTRADA','SALIDA','AJUSTE','ESTADO')),
    motivo             NVARCHAR(15) NOT NULL
        CHECK (motivo IN ('COMPRA','INICIAL','RETAZO','CORTE','VENTA','DEFECTO','RESERVA','LIBERACION','AJUSTE')),
    cantidad           DECIMAL(10,2) NOT NULL, -- cajas movidas, o 1 si es una pieza
    stock_resultante   INT NULL,               -- cajas: stock despues del movimiento
    id_usuario         INT NULL,
    id_pedido          INT NULL,
    id_compra_detalle  INT NULL,
    observacion        NVARCHAR(255) NULL,
    CONSTRAINT fk_mov_variante FOREIGN KEY (id_variante)
        REFERENCES dbo.producto_variante(id_variante) ON DELETE NO ACTION,
    CONSTRAINT fk_mov_pieza FOREIGN KEY (id_pieza)
        REFERENCES dbo.inventario_piezas(id_pieza) ON DELETE NO ACTION,
    CONSTRAINT fk_mov_usuario FOREIGN KEY (id_usuario)
        REFERENCES dbo.usuarios(id_usuario) ON DELETE SET NULL,
    CONSTRAINT fk_mov_pedido FOREIGN KEY (id_pedido)
        REFERENCES dbo.pedidos(id_pedido) ON DELETE SET NULL,
    CONSTRAINT fk_mov_compra_detalle FOREIGN KEY (id_compra_detalle)
        REFERENCES dbo.compra_detalle(id_compra_detalle) ON DELETE SET NULL
);
GO

-- ------------------------------------------------------------
-- Pagos, metodos de pago y comprobantes
-- ------------------------------------------------------------
IF OBJECT_ID(N'dbo.metodos_pago', N'U') IS NULL
CREATE TABLE dbo.metodos_pago (
    id_metodo_pago  INT IDENTITY(1,1) PRIMARY KEY,
    nombre          NVARCHAR(50) NOT NULL UNIQUE  -- efectivo, tarjeta, yape, transferencia...
);
GO

IF OBJECT_ID(N'dbo.pagos', N'U') IS NULL
CREATE TABLE dbo.pagos (
    id_pago       INT IDENTITY(1,1) PRIMARY KEY,
    id_pedido     INT NOT NULL,
    fecha         DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru(),
    monto_total   DECIMAL(10,2) NOT NULL,
    -- PAGO entra dinero, VUELTO es el cambio y DEVOLUCION el reembolso.
    tipo          NVARCHAR(12) NOT NULL CONSTRAINT df_pagos_tipo DEFAULT N'PAGO'
        CONSTRAINT ck_pagos_tipo CHECK (tipo IN (N'PAGO', N'VUELTO', N'DEVOLUCION')),
    -- El vuelto apunta al pago que lo origino.
    id_pago_padre INT NULL,
    CONSTRAINT fk_pago_pedido FOREIGN KEY (id_pedido)
        REFERENCES dbo.pedidos(id_pedido) ON DELETE CASCADE,
    CONSTRAINT fk_pago_padre FOREIGN KEY (id_pago_padre)
        REFERENCES dbo.pagos(id_pago)
);
GO

-- Bases anteriores: agrega el tipo de movimiento y el padre del vuelto
IF COL_LENGTH('dbo.pagos', 'tipo') IS NULL
    ALTER TABLE dbo.pagos ADD tipo NVARCHAR(12) NOT NULL
        CONSTRAINT df_pagos_tipo DEFAULT N'PAGO';
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'ck_pagos_tipo'
                 AND parent_object_id = OBJECT_ID('dbo.pagos'))
    ALTER TABLE dbo.pagos ADD CONSTRAINT ck_pagos_tipo
        CHECK (tipo IN (N'PAGO', N'VUELTO', N'DEVOLUCION'));
GO
IF COL_LENGTH('dbo.pagos', 'id_pago_padre') IS NULL
    ALTER TABLE dbo.pagos ADD id_pago_padre INT NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys
               WHERE name = 'fk_pago_padre'
                 AND parent_object_id = OBJECT_ID('dbo.pagos'))
    ALTER TABLE dbo.pagos ADD CONSTRAINT fk_pago_padre
        FOREIGN KEY (id_pago_padre) REFERENCES dbo.pagos(id_pago);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'ix_pagos_padre'
                 AND object_id = OBJECT_ID('dbo.pagos'))
    CREATE INDEX ix_pagos_padre ON dbo.pagos(id_pago_padre);
GO

-- Los vueltos historicos se grabaron como cabeceras negativas.
UPDATE dbo.pagos SET tipo = N'VUELTO'
WHERE monto_total < 0 AND tipo = N'PAGO';
GO
UPDATE v
SET id_pago_padre = (
        SELECT MAX(p.id_pago)
        FROM dbo.pagos p
        WHERE p.id_pedido = v.id_pedido
          AND p.id_pago < v.id_pago
          AND p.tipo = N'PAGO'
          AND p.monto_total > 0)
FROM dbo.pagos v
WHERE v.tipo = N'VUELTO' AND v.id_pago_padre IS NULL;
GO

IF OBJECT_ID(N'dbo.detalle_pago', N'U') IS NULL
CREATE TABLE dbo.detalle_pago (
    id_detalle_pago  INT IDENTITY(1,1) PRIMARY KEY,
    id_pago          INT NOT NULL,
    id_metodo_pago   INT NOT NULL,
    monto            DECIMAL(10,2) NOT NULL,
    CONSTRAINT fk_dp_pago FOREIGN KEY (id_pago)
        REFERENCES dbo.pagos(id_pago) ON DELETE CASCADE,
    CONSTRAINT fk_dp_metodo FOREIGN KEY (id_metodo_pago)
        REFERENCES dbo.metodos_pago(id_metodo_pago) ON DELETE NO ACTION
);
GO

IF OBJECT_ID(N'dbo.comprobante_pago', N'U') IS NULL
CREATE TABLE dbo.comprobante_pago (
    id_comprobante    INT IDENTITY(1,1) PRIMARY KEY,
    id_pago           INT NOT NULL UNIQUE,
    tipo_comprobante  NVARCHAR(10) NOT NULL
        CHECK (tipo_comprobante IN ('BOLETA','FACTURA')),
    serie             NVARCHAR(10) NOT NULL,
    numero            NVARCHAR(20) NOT NULL,
    fecha_emision     DATETIME2 NOT NULL DEFAULT dbo.fn_hora_peru(),
    CONSTRAINT fk_comp_pago FOREIGN KEY (id_pago)
        REFERENCES dbo.pagos(id_pago) ON DELETE CASCADE
);
GO

-- ------------------------------------------------------------
-- Indices de apoyo para los reportes mas frecuentes
-- ------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_pedidos_fecha' AND object_id = OBJECT_ID(N'dbo.pedidos'))
    CREATE INDEX idx_pedidos_fecha ON dbo.pedidos(fecha);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_pedidos_cliente' AND object_id = OBJECT_ID(N'dbo.pedidos'))
    CREATE INDEX idx_pedidos_cliente ON dbo.pedidos(id_cliente);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_compras_fecha' AND object_id = OBJECT_ID(N'dbo.compras'))
    CREATE INDEX idx_compras_fecha ON dbo.compras(fecha);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_compras_motivo' AND object_id = OBJECT_ID(N'dbo.compras'))
    CREATE INDEX idx_compras_motivo ON dbo.compras(motivo);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_piezas_variante_estado' AND object_id = OBJECT_ID(N'dbo.inventario_piezas'))
    CREATE INDEX idx_piezas_variante_estado ON dbo.inventario_piezas(id_variante, estado);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_piezas_medidas' AND object_id = OBJECT_ID(N'dbo.inventario_piezas'))
    CREATE INDEX idx_piezas_medidas ON dbo.inventario_piezas(ancho_cm, alto_cm);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_mov_fecha' AND object_id = OBJECT_ID(N'dbo.movimientos_inventario'))
    CREATE INDEX idx_mov_fecha ON dbo.movimientos_inventario(fecha);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_mov_variante' AND object_id = OBJECT_ID(N'dbo.movimientos_inventario'))
    CREATE INDEX idx_mov_variante ON dbo.movimientos_inventario(id_variante, fecha);
GO

-- ------------------------------------------------------------
-- Bases ya creadas: cambia la fecha por defecto de SYSDATETIME() (hora del
-- servidor) a dbo.fn_hora_peru() (hora de Peru). Solo toca el valor por
-- defecto de cada columna; no modifica ningun dato guardado.
-- ------------------------------------------------------------
DECLARE @columnas TABLE (tabla SYSNAME, columna SYSNAME);
INSERT INTO @columnas VALUES
    ('usuarios', 'fecha_creacion'),
    ('usuario_mensajes_descartados', 'fecha_descarte'),
    ('pedidos', 'fecha'),
    ('inventario_piezas', 'fecha_ingreso'),
    ('movimientos_inventario', 'fecha'),
    ('pagos', 'fecha'),
    ('comprobante_pago', 'fecha_emision');

DECLARE @tabla SYSNAME, @columna SYSNAME, @df SYSNAME, @sql NVARCHAR(MAX);
DECLARE cur_fechas CURSOR LOCAL FAST_FORWARD FOR SELECT tabla, columna FROM @columnas;
OPEN cur_fechas;
FETCH NEXT FROM cur_fechas INTO @tabla, @columna;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @df = NULL;
    SELECT @df = dc.name
    FROM sys.default_constraints dc
    INNER JOIN sys.columns c ON c.object_id = dc.parent_object_id AND c.column_id = dc.parent_column_id
    WHERE dc.parent_object_id = OBJECT_ID(N'dbo.' + @tabla) AND c.name = @columna
      AND dc.definition NOT LIKE N'%fn_hora_peru%';

    IF @df IS NOT NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.' + QUOTENAME(@tabla) + N' DROP CONSTRAINT ' + QUOTENAME(@df) + N'; ' +
                   N'ALTER TABLE dbo.' + QUOTENAME(@tabla) + N' ADD DEFAULT dbo.fn_hora_peru() FOR ' + QUOTENAME(@columna) + N';';
        EXEC sp_executesql @sql;
    END
    FETCH NEXT FROM cur_fechas INTO @tabla, @columna;
END
CLOSE cur_fechas;
DEALLOCATE cur_fechas;
GO

-- ------------------------------------------------------------
-- Bases ya creadas: usuario_preferencias.tema tenia un CHECK que solo
-- permitia CLARO y OSCURO. Se reemplaza para aceptar los temas nuevos
-- (AZULCLARO / AZULOSCURO). En una base nueva el CHECK ya nace correcto.
-- ------------------------------------------------------------
DECLARE @ckTema SYSNAME, @sqlTema NVARCHAR(MAX);
SELECT @ckTema = name
FROM sys.check_constraints
WHERE parent_object_id = OBJECT_ID(N'dbo.usuario_preferencias')
  AND definition LIKE N'%tema%'
  AND definition NOT LIKE N'%AZULCLARO%';

IF @ckTema IS NOT NULL
BEGIN
    SET @sqlTema = N'ALTER TABLE dbo.usuario_preferencias DROP CONSTRAINT ' + QUOTENAME(@ckTema) + N';';
    EXEC sp_executesql @sqlTema;
    ALTER TABLE dbo.usuario_preferencias ADD CONSTRAINT ck_tema_v2
        CHECK (tema IN ('CLARO', 'OSCURO', 'AZULCLARO', 'AZULOSCURO'));
END
GO

-- ------------------------------------------------------------
-- Bases ya creadas: reclasificacion de los productos 2 y 3 como accesorios
--    id 2 -> ACCESORIO / TARUGO   / PLASTICO
--    id 3 -> ACCESORIO / TORNILLO / AUTORROSCANTE
-- Solo ajusta categoria, tipo y color; no toca nombre ni variantes.
-- ------------------------------------------------------------
UPDATE dbo.productos SET categoria = 'ACCESORIO', tipo = 'TARUGO',   color = 'PLASTICO'      WHERE id_producto = 2;
UPDATE dbo.productos SET categoria = 'ACCESORIO', tipo = 'TORNILLO', color = 'AUTORROSCANTE' WHERE id_producto = 3;
GO

-- ============================================================
-- 2) VISTAS
-- ============================================================

-- Variante con un nombre legible: "Vidrio catedral (4 mm)", "Aluminio u13 negro", etc.
CREATE OR ALTER VIEW dbo.vw_inv_variantes AS
SELECT pv.id_variante,
       p.id_producto,
       p.categoria,
       p.tipo,
       p.color,
       c.espesor_cm,
       c.medida_cm,
       p.nombre
         + ISNULL(' ' + NULLIF(p.color, ''), '')
         + ISNULL(' - espesor ' + CONVERT(NVARCHAR(10), CONVERT(DECIMAL(6,2), c.espesor_cm)) + ' cm', '')
         + ISNULL(' - medida ' + CONVERT(NVARCHAR(10), CONVERT(DECIMAL(6,2), c.medida_cm)) + ' cm', '') AS producto,
       pv.unidad_costo,
       pv.precio_unitario,
       pv.stock_minimo
FROM dbo.producto_variante pv
INNER JOIN dbo.productos p       ON p.id_producto = pv.id_producto
INNER JOIN dbo.caracteristicas c ON c.id_caracteristica = pv.id_caracteristica
WHERE p.activo = 1;
GO

-- Piezas de vidrio/aluminio con el nombre del producto
CREATE OR ALTER VIEW dbo.vw_inv_piezas AS
SELECT ip.id_pieza,
       ip.id_variante,
       v.categoria,
       v.producto,
       ip.ancho_cm,
       ip.alto_cm,
       ip.largo_cm,
       CONVERT(DECIMAL(12,2), ip.ancho_cm * ip.alto_cm) AS area_cm2,
       ip.estado,
       ip.origen,
       ip.id_pieza_origen,
       ip.id_compra_detalle,
       ip.fecha_ingreso
FROM dbo.inventario_piezas ip
INNER JOIN dbo.vw_inv_variantes v ON v.id_variante = ip.id_variante;
GO

-- Resumen por variante: cuanto hay y si esta por debajo del minimo
CREATE OR ALTER VIEW dbo.vw_inv_resumen AS
SELECT v.id_variante,
       v.categoria,
       v.producto,
       v.unidad_costo,
       v.precio_unitario,
       ISNULL(pz.piezas_disponibles, 0) AS piezas_disponibles,
       ISNULL(pz.piezas_reservadas, 0)  AS piezas_reservadas,
       ISNULL(pz.area_disponible_cm2, 0) AS area_disponible_cm2,
       ISNULL(pz.largo_disponible_cm, 0) AS largo_disponible_cm,
       ISNULL(ic.stock_cajas, 0)         AS stock_cajas,
       -- CAJA (tornillos/tarugos) y UNIDAD (accesorios) se cuentan por cantidad; el resto por piezas
       CASE WHEN v.unidad_costo IN ('CAJA','UNIDAD') THEN ISNULL(ic.stock_cajas, 0)
            ELSE ISNULL(pz.piezas_disponibles, 0) END AS existencias,
       v.stock_minimo,
       CONVERT(BIT, CASE WHEN (CASE WHEN v.unidad_costo IN ('CAJA','UNIDAD') THEN ISNULL(ic.stock_cajas, 0)
                                     ELSE ISNULL(pz.piezas_disponibles, 0) END) <= v.stock_minimo
                         AND v.stock_minimo > 0
                    THEN 1 ELSE 0 END) AS bajo_minimo
FROM dbo.vw_inv_variantes v
LEFT JOIN (
    SELECT id_variante,
           SUM(CASE WHEN estado = 'DISPONIBLE' THEN 1 ELSE 0 END) AS piezas_disponibles,
           SUM(CASE WHEN estado = 'RESERVADA'  THEN 1 ELSE 0 END) AS piezas_reservadas,
           SUM(CASE WHEN estado = 'DISPONIBLE' THEN ancho_cm * alto_cm ELSE 0 END) AS area_disponible_cm2,
           SUM(CASE WHEN estado = 'DISPONIBLE' THEN largo_cm ELSE 0 END) AS largo_disponible_cm
    FROM dbo.inventario_piezas
    GROUP BY id_variante
) pz ON pz.id_variante = v.id_variante
LEFT JOIN dbo.inventario_cajas ic ON ic.id_variante = v.id_variante;
GO

-- Kardex legible
CREATE OR ALTER VIEW dbo.vw_inv_movimientos AS
SELECT m.id_movimiento,
       m.fecha,
       m.id_variante,
       v.categoria,
       v.producto,
       m.id_pieza,
       m.tipo,
       m.motivo,
       m.cantidad,
       m.stock_resultante,
       u.nombre AS usuario,
       m.id_pedido,
       m.id_compra_detalle,
       m.observacion
FROM dbo.movimientos_inventario m
LEFT JOIN dbo.vw_inv_variantes v ON v.id_variante = m.id_variante
LEFT JOIN dbo.usuarios u         ON u.id_usuario = m.id_usuario;
GO

-- ============================================================
-- TIPOS DE TABLA (TVP) para registrar un pedido completo de una sola vez
-- Nota: SQL Server no permite "CREATE OR ALTER TYPE". Si necesitas cambiar
-- las columnas de alguno de estos tipos, primero hay que hacer
-- DROP TYPE dbo.TVP_... (y recrear sp_ped_registrar, porque lo usa).
-- ============================================================

-- Migracion: el TVP de items gano la columna id_modelo. Si el tipo existe
-- pero le falta, se dropea el SP y el tipo para poder recrearlos abajo.
IF EXISTS (SELECT 1 FROM sys.types WHERE name = 'TVP_PedidoItem' AND is_table_type = 1)
   AND NOT EXISTS (SELECT 1 FROM sys.columns c
                   INNER JOIN sys.types t ON t.user_type_id = c.user_type_id
                   WHERE t.name = 'TVP_PedidoItem' AND c.name = 'id_modelo')
BEGIN
    IF OBJECT_ID(N'dbo.sp_ped_registrar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_registrar;
    DROP TYPE dbo.TVP_PedidoItem;
END
GO

-- CREATE TYPE debe ser la unica sentencia del lote: se crea con EXEC dinamico
IF NOT EXISTS (SELECT 1 FROM sys.types WHERE name = 'TVP_PedidoItem' AND is_table_type = 1)
    EXEC(N'CREATE TYPE dbo.TVP_PedidoItem AS TABLE (
    id_temp            INT NOT NULL PRIMARY KEY,
    tipo                NVARCHAR(20) NOT NULL,   -- VENTANA / MAMPARA / VIDRIO_SUELTO / CAJA
    etiqueta            NVARCHAR(50) NULL,
    ancho_cm            DECIMAL(10,2) NULL,
    alto_cm             DECIMAL(10,2) NULL,
    precio_materiales   DECIMAL(10,2) NULL,
    costo_extra         DECIMAL(10,2) NOT NULL,
    mano_obra           DECIMAL(10,2) NOT NULL,
    total               DECIMAL(10,2) NULL,
    id_modelo           INT NULL                 -- modelo de ventana (NULL si no aplica)
);');
GO

IF NOT EXISTS (SELECT 1 FROM sys.types WHERE name = 'TVP_PedidoDetalle' AND is_table_type = 1)
    EXEC(N'CREATE TYPE dbo.TVP_PedidoDetalle AS TABLE (
    id_temp         INT NOT NULL PRIMARY KEY,
    id_item_temp    INT NOT NULL,
    id_variante     INT NOT NULL,
    accion          NVARCHAR(20) NOT NULL,   -- USA_EXISTENTE / CORTA_PIEZA / COMPRA_NUEVA
    id_pieza        INT NULL,                -- pieza a usar o a cortar; NULL si es COMPRA_NUEVA
    ancho_cm        DECIMAL(10,2) NULL,
    alto_cm         DECIMAL(10,2) NULL,
    largo_cm        DECIMAL(10,2) NULL,
    cantidad_cajas  INT NULL,
    subtotal        DECIMAL(10,2) NOT NULL
);');
GO

IF NOT EXISTS (SELECT 1 FROM sys.types WHERE name = 'TVP_PedidoMedida' AND is_table_type = 1)
    EXEC(N'CREATE TYPE dbo.TVP_PedidoMedida AS TABLE (
    id_detalle_temp INT NOT NULL,
    etiqueta        NVARCHAR(20) NOT NULL,   -- ANCHO_SUP, ANCHO_INF, ALTO_IZQ, ALTO_DER
    valor_cm        DECIMAL(10,2) NOT NULL
);');
GO
IF OBJECT_ID(N'dbo.sp_inv_ingresar_pieza', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_inv_ingresar_pieza;
GO


-- ============================================================
-- 2) PROCEDIMIENTOS ALMACENADOS / FUNCIONES
-- Cada procedimiento hace su trabajo dentro de una TRANSACCION: o se guarda todo
-- (el cambio + su registro en el kardex) o no se guarda nada (ROLLBACK en el CATCH).
-- Si se llaman dentro de una transaccion ajena (ej: el modulo de compras), usan un
-- punto de guardado (SAVE TRANSACTION): al fallar deshacen solo su parte y no
-- anulan la transaccion de quien los llamo.
-- Los errores de negocio se lanzan con THROW 50000+ y el mensaje llega
-- tal cual a la pantalla.
-- ============================================================

-- ------------------------------------------------------------
-- Ingresar una pieza de vidrio o aluminio
-- @origen: COMPRA (viene de compra_detalle), RETAZO (sobrante de un corte)
--          o INICIAL (ya estaba en el almacen)
-- Devuelve: id_pieza
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_inv_ingresar_pieza
    @id_variante        INT,
    @ancho_cm           DECIMAL(9,3) = NULL,
    @alto_cm            DECIMAL(9,3) = NULL,
    @largo_cm           DECIMAL(9,3) = NULL,
    @origen             NVARCHAR(10),
    @id_compra_detalle  INT = NULL,
    @id_pieza_origen    INT = NULL,
    @id_usuario         INT = NULL,
    @observacion        NVARCHAR(255) = NULL,
    @fecha              DATETIME2 = NULL   -- la fecha la envia la aplicacion (si viene NULL usa el servidor)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;  -- ¿me llamaron dentro de otra transaccion?

    DECLARE @unidad NVARCHAR(10) = (SELECT unidad_costo FROM dbo.producto_variante WHERE id_variante = @id_variante);

    IF @unidad IS NULL
        THROW 50001, 'La variante de producto no existe.', 1;
    IF @unidad IN ('CAJA','UNIDAD')
        THROW 50002, 'Tornillos, tarugos y accesorios por unidad se manejan por cantidad, no por piezas.', 1;
    IF @unidad IN ('CM2','PIE2') AND (ISNULL(@ancho_cm, 0) <= 0 OR ISNULL(@alto_cm, 0) <= 0)
        THROW 50003, 'Para vidrio ingrese ancho y alto mayores a cero.', 1;
    IF @unidad = 'CM_LINEAL' AND ISNULL(@largo_cm, 0) <= 0
        THROW 50004, 'Para aluminio ingrese el largo mayor a cero.', 1;
    IF @origen = 'COMPRA' AND @id_compra_detalle IS NULL
        THROW 50005, 'Una pieza de origen COMPRA debe indicar el detalle de compra.', 1;
    IF @origen = 'RETAZO' AND @id_pieza_origen IS NULL
        THROW 50006, 'Un retazo debe indicar la pieza de la que salio.', 1;

    -- Solo se guardan las medidas que corresponden al tipo de material
    IF @unidad IN ('CM2','PIE2') SET @largo_cm = NULL;   -- vidrio (por cm2 o por pie2)
    IF @unidad = 'CM_LINEAL' SELECT @ancho_cm = NULL, @alto_cm = NULL;

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_inv;  -- propia, o punto de guardado

        INSERT INTO dbo.inventario_piezas (id_variante, id_pieza_origen, id_compra_detalle, ancho_cm, alto_cm, largo_cm, estado, origen, fecha_ingreso)
        VALUES (@id_variante, @id_pieza_origen, @id_compra_detalle, @ancho_cm, @alto_cm, @largo_cm, 'DISPONIBLE', @origen, ISNULL(@fecha, dbo.fn_hora_peru()));

        DECLARE @id_pieza INT = SCOPE_IDENTITY();

        INSERT INTO dbo.movimientos_inventario (id_variante, id_pieza, tipo, motivo, cantidad, id_usuario, id_compra_detalle, observacion, fecha)
        VALUES (@id_variante, @id_pieza, 'ENTRADA', @origen, 1, @id_usuario, @id_compra_detalle, @observacion, ISNULL(@fecha, dbo.fn_hora_peru()));

    IF @tran_externa = 0 COMMIT TRANSACTION;  -- si es de otro, el que la abrio decide el COMMIT
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;          -- deshace todo lo que se alcanzo a hacer
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_inv;   -- deshace SOLO lo de este procedimiento, no la transaccion de quien lo llamo
        THROW;                             -- y devuelve el error a la aplicacion
    END CATCH

    SELECT @id_pieza AS id_pieza;
END
GO
IF OBJECT_ID(N'dbo.sp_inv_cambiar_estado_pieza', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_inv_cambiar_estado_pieza;
GO


-- ------------------------------------------------------------
-- Cambiar el estado de una pieza
--   DISPONIBLE -> RESERVADA | VENDIDA | CONSUMIDA | DEFECTUOSA
--   RESERVADA  -> DISPONIBLE | VENDIDA | CONSUMIDA | DEFECTUOSA
--   VENDIDA, CONSUMIDA -> DEFECTUOSA (una pieza ya usada puede resultar rota)
--   DEFECTUOSA es final (la pieza quedo inutilizable)
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_inv_cambiar_estado_pieza
    @id_pieza     INT,
    @estado       NVARCHAR(15),
    @id_usuario   INT = NULL,
    @id_pedido    INT = NULL,
    @observacion  NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;  -- ¿me llamaron dentro de otra transaccion?

    IF @estado NOT IN ('DISPONIBLE','RESERVADA','VENDIDA','CONSUMIDA','DEFECTUOSA')
        THROW 50010, 'Estado de pieza no valido.', 1;

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_inv;  -- propia, o punto de guardado

        DECLARE @estado_actual NVARCHAR(15), @id_variante INT;
        SELECT @estado_actual = estado, @id_variante = id_variante
        FROM dbo.inventario_piezas WITH (UPDLOCK, ROWLOCK)
        WHERE id_pieza = @id_pieza;

        IF @estado_actual IS NULL
            THROW 50011, 'La pieza no existe.', 1;
        IF @estado_actual = @estado
            THROW 50012, 'La pieza ya tiene ese estado.', 1;
        -- Una pieza ya usada (vendida/consumida) solo puede pasar a DEFECTUOSA
        -- (p.ej. se rompio durante la instalacion): es un estado terminal especial.
        IF @estado_actual IN ('VENDIDA','CONSUMIDA','DEFECTUOSA') AND @estado <> 'DEFECTUOSA'
            THROW 50013, 'La pieza ya salio del inventario (vendida, consumida o defectuosa) y no puede cambiar de estado.', 1;

        UPDATE dbo.inventario_piezas SET estado = @estado WHERE id_pieza = @id_pieza;

        DECLARE @tipo NVARCHAR(10) =
            CASE WHEN @estado IN ('RESERVADA','DISPONIBLE') THEN 'ESTADO' ELSE 'SALIDA' END;
        DECLARE @motivo NVARCHAR(15) =
            CASE @estado WHEN 'RESERVADA'  THEN 'RESERVA'
                         WHEN 'DISPONIBLE' THEN 'LIBERACION'
                         WHEN 'VENDIDA'    THEN 'VENTA'
                         WHEN 'CONSUMIDA'  THEN 'CORTE'
                         WHEN 'DEFECTUOSA' THEN 'DEFECTO' END;

        INSERT INTO dbo.movimientos_inventario (id_variante, id_pieza, tipo, motivo, cantidad, id_usuario, id_pedido, observacion)
        VALUES (@id_variante, @id_pieza, @tipo, @motivo, 1, @id_usuario, @id_pedido,
                ISNULL(@observacion, @estado_actual + ' -> ' + @estado));

    IF @tran_externa = 0 COMMIT TRANSACTION;  -- si es de otro, el que la abrio decide el COMMIT
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;          -- deshace todo lo que se alcanzo a hacer
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_inv;   -- deshace SOLO lo de este procedimiento, no la transaccion de quien lo llamo
        THROW;                             -- y devuelve el error a la aplicacion
    END CATCH
END
GO
IF OBJECT_ID(N'dbo.sp_inv_cortar_pieza', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_inv_cortar_pieza;
GO


-- ------------------------------------------------------------
-- Cortar una pieza
-- Se indica la medida que se corta; el sistema:
--   1. Marca la pieza original como CONSUMIDA
--   2. Calcula y registra los retazos que sobran (si son utiles)
--      Vidrio (ancho W x alto H, corte a x b):
--        retazo 1 = franja lateral   (W - a) x H
--        retazo 2 = franja inferior   a x (H - b)
--      Aluminio (largo L, corte l): retazo = L - l
--   Si el corte no entra derecho pero si girado 90 grados, se gira automaticamente.
--   Un sobrante menor a @minimo_util_cm en algun lado se considera desperdicio.
-- Devuelve: los retazos generados (puede ser 0, 1 o 2 filas)
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_inv_cortar_pieza
    @id_pieza        INT,
    @ancho_corte     DECIMAL(9,3) = NULL,
    @alto_corte      DECIMAL(9,3) = NULL,
    @largo_corte     DECIMAL(9,3) = NULL,
    @minimo_util_cm  DECIMAL(9,3) = 10,
    @id_usuario      INT = NULL,
    @id_pedido       INT = NULL,
    @observacion     NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;  -- ¿me llamaron dentro de otra transaccion?

    DECLARE @retazos TABLE (n INT IDENTITY(1,1), id_pieza INT, ancho_cm DECIMAL(9,3), alto_cm DECIMAL(9,3), largo_cm DECIMAL(9,3));

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_inv;  -- propia, o punto de guardado

        DECLARE @estado NVARCHAR(15), @id_variante INT, @W DECIMAL(9,3), @H DECIMAL(9,3), @L DECIMAL(9,3);
        SELECT @estado = estado, @id_variante = id_variante, @W = ancho_cm, @H = alto_cm, @L = largo_cm
        FROM dbo.inventario_piezas WITH (UPDLOCK, ROWLOCK)
        WHERE id_pieza = @id_pieza;

        IF @estado IS NULL
            THROW 50020, 'La pieza no existe.', 1;
        IF @estado NOT IN ('DISPONIBLE','RESERVADA')
            THROW 50021, 'Solo se pueden cortar piezas DISPONIBLES o RESERVADAS.', 1;

        IF @L IS NULL  -- vidrio
        BEGIN
            IF ISNULL(@ancho_corte, 0) <= 0 OR ISNULL(@alto_corte, 0) <= 0
                THROW 50022, 'Ingrese ancho y alto del corte.', 1;

            IF NOT (@ancho_corte <= @W AND @alto_corte <= @H)
            BEGIN
                IF @alto_corte <= @W AND @ancho_corte <= @H
                BEGIN  -- entra girado
                    DECLARE @tmp DECIMAL(9,3) = @ancho_corte;
                    SET @ancho_corte = @alto_corte;
                    SET @alto_corte = @tmp;
                END
                ELSE
                    THROW 50023, 'El corte es mas grande que la pieza.', 1;
            END

            -- franja lateral: (W - a) x H
            IF @W - @ancho_corte >= @minimo_util_cm AND @H >= @minimo_util_cm
                INSERT INTO @retazos (ancho_cm, alto_cm) VALUES (@W - @ancho_corte, @H);
            -- franja inferior: a x (H - b)
            IF @H - @alto_corte >= @minimo_util_cm AND @ancho_corte >= @minimo_util_cm
                INSERT INTO @retazos (ancho_cm, alto_cm) VALUES (@ancho_corte, @H - @alto_corte);
        END
        ELSE           -- aluminio
        BEGIN
            IF ISNULL(@largo_corte, 0) <= 0
                THROW 50024, 'Ingrese el largo del corte.', 1;
            IF @largo_corte > @L
                THROW 50025, 'El corte es mas largo que la pieza.', 1;

            IF @L - @largo_corte >= @minimo_util_cm
                INSERT INTO @retazos (largo_cm) VALUES (@L - @largo_corte);
        END

        -- 1. la pieza original sale del inventario
        UPDATE dbo.inventario_piezas SET estado = 'CONSUMIDA' WHERE id_pieza = @id_pieza;

        INSERT INTO dbo.movimientos_inventario (id_variante, id_pieza, tipo, motivo, cantidad, id_usuario, id_pedido, observacion)
        VALUES (@id_variante, @id_pieza, 'SALIDA', 'CORTE', 1, @id_usuario, @id_pedido,
                ISNULL(@observacion, 'Corte de ' +
                    CASE WHEN @L IS NULL
                         THEN CONVERT(NVARCHAR(12), @ancho_corte) + ' x ' + CONVERT(NVARCHAR(12), @alto_corte) + ' cm'
                         ELSE CONVERT(NVARCHAR(12), @largo_corte) + ' cm' END));

        -- 2. cada retazo util entra como pieza nueva
        DECLARE @n INT = 1, @total INT = (SELECT COUNT(*) FROM @retazos), @nuevo INT;
        WHILE @n <= @total
        BEGIN
            INSERT INTO dbo.inventario_piezas (id_variante, id_pieza_origen, ancho_cm, alto_cm, largo_cm, estado, origen)
            SELECT @id_variante, @id_pieza, ancho_cm, alto_cm, largo_cm, 'DISPONIBLE', 'RETAZO'
            FROM @retazos WHERE n = @n;
            SET @nuevo = SCOPE_IDENTITY();

            INSERT INTO dbo.movimientos_inventario (id_variante, id_pieza, tipo, motivo, cantidad, id_usuario, id_pedido, observacion)
            VALUES (@id_variante, @nuevo, 'ENTRADA', 'RETAZO', 1, @id_usuario, @id_pedido,
                    'Retazo de la pieza #' + CONVERT(NVARCHAR(12), @id_pieza));

            UPDATE @retazos SET id_pieza = @nuevo WHERE n = @n;
            SET @n += 1;
        END

    IF @tran_externa = 0 COMMIT TRANSACTION;  -- si es de otro, el que la abrio decide el COMMIT
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;          -- deshace todo lo que se alcanzo a hacer
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_inv;   -- deshace SOLO lo de este procedimiento, no la transaccion de quien lo llamo
        THROW;                             -- y devuelve el error a la aplicacion
    END CATCH

    SELECT id_pieza, ancho_cm, alto_cm, largo_cm FROM @retazos;
END
GO
IF OBJECT_ID(N'dbo.sp_inv_mover_cajas', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_inv_mover_cajas;
GO


-- ------------------------------------------------------------
-- Mover cajas o unidades (tornillos / tarugos por CAJA, accesorios por UNIDAD)
--   ENTRADA: suma @cantidad          (motivo COMPRA, INICIAL o AJUSTE)
--   SALIDA:  resta @cantidad         (motivo VENTA, DEFECTO o AJUSTE) - valida stock
--   AJUSTE:  el stock pasa a ser exactamente @cantidad (conteo fisico)
-- Si la variante todavia no tiene fila en inventario_cajas, se crea.
-- Devuelve: stock_resultante
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_inv_mover_cajas
    @id_variante        INT,
    @tipo               NVARCHAR(10),
    @cantidad           INT,
    @motivo             NVARCHAR(15),
    @id_usuario         INT = NULL,
    @id_pedido          INT = NULL,
    @id_compra_detalle  INT = NULL,
    @observacion        NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;  -- ¿me llamaron dentro de otra transaccion?

    DECLARE @unidad NVARCHAR(10) = (SELECT unidad_costo FROM dbo.producto_variante WHERE id_variante = @id_variante);

    IF @unidad IS NULL
        THROW 50030, 'La variante de producto no existe.', 1;
    IF @unidad NOT IN ('CAJA','UNIDAD')
        THROW 50031, 'Vidrio y aluminio se manejan por piezas, no por cantidad.', 1;
    DECLARE @nombre_unidad NVARCHAR(10) = CASE @unidad WHEN 'UNIDAD' THEN 'unidades' ELSE 'cajas' END;
    IF @tipo NOT IN ('ENTRADA','SALIDA','AJUSTE')
        THROW 50032, 'Tipo de movimiento no valido.', 1;
    IF @cantidad < 0 OR (@cantidad = 0 AND @tipo <> 'AJUSTE')
        THROW 50033, 'La cantidad debe ser mayor a cero.', 1;

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_inv;  -- propia, o punto de guardado

        IF NOT EXISTS (SELECT 1 FROM dbo.inventario_cajas WITH (UPDLOCK, HOLDLOCK) WHERE id_variante = @id_variante)
            INSERT INTO dbo.inventario_cajas (id_variante, stock_cajas) VALUES (@id_variante, 0);

        DECLARE @actual INT = (SELECT stock_cajas FROM dbo.inventario_cajas WITH (UPDLOCK) WHERE id_variante = @id_variante);
        DECLARE @nuevo INT =
            CASE @tipo WHEN 'ENTRADA' THEN @actual + @cantidad
                       WHEN 'SALIDA'  THEN @actual - @cantidad
                       ELSE @cantidad END;

        IF @nuevo < 0
        BEGIN
            DECLARE @msg NVARCHAR(200) = 'Stock insuficiente: hay ' + CONVERT(NVARCHAR(12), @actual)
                                       + ' ' + @nombre_unidad + ' y se quieren sacar ' + CONVERT(NVARCHAR(12), @cantidad) + '.';
            THROW 50034, @msg, 1;
        END

        UPDATE dbo.inventario_cajas SET stock_cajas = @nuevo WHERE id_variante = @id_variante;

        INSERT INTO dbo.movimientos_inventario (id_variante, tipo, motivo, cantidad, stock_resultante, id_usuario, id_pedido, id_compra_detalle, observacion)
        VALUES (@id_variante, @tipo, @motivo,
                CASE WHEN @tipo = 'AJUSTE' THEN @nuevo - @actual ELSE @cantidad END,
                @nuevo, @id_usuario, @id_pedido, @id_compra_detalle,
                ISNULL(@observacion, CASE WHEN @tipo = 'AJUSTE'
                                          THEN 'Ajuste de ' + CONVERT(NVARCHAR(12), @actual) + ' a ' + CONVERT(NVARCHAR(12), @nuevo) + ' ' + @nombre_unidad
                                          END));

    IF @tran_externa = 0 COMMIT TRANSACTION;  -- si es de otro, el que la abrio decide el COMMIT
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;          -- deshace todo lo que se alcanzo a hacer
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_inv;   -- deshace SOLO lo de este procedimiento, no la transaccion de quien lo llamo
        THROW;                             -- y devuelve el error a la aplicacion
    END CATCH

    SELECT @nuevo AS stock_resultante;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_registrar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_registrar;
GO


-- ------------------------------------------------------------
-- Registrar un pedido completo (uno o mas items: ventanas, mamparas,
-- vidrios sueltos, cajas) en una sola transaccion: o se guarda todo
-- (pedido + items + detalles + medidas + movimientos de inventario)
-- o no se guarda nada.
-- Cada fila de @Detalles resuelve su propia pieza segun @accion:
--   USA_EXISTENTE  -> reserva/vende la pieza indicada en @id_pieza
--   CORTA_PIEZA    -> corta @id_pieza y genera retazo(s) automaticamente
--   COMPRA_NUEVA   -> no toca inventario; el item queda PENDIENTE hasta
--                     que se registre la compra y se enlace despues
-- Devuelve: @id_pedido
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_registrar
    @id_cliente INT,
    @id_usuario INT,
    @fecha      DATETIME2 = NULL,   -- la fecha la envia la aplicacion (si viene NULL usa el servidor)
    @Items      dbo.TVP_PedidoItem    READONLY,
    @Detalles   dbo.TVP_PedidoDetalle READONLY,
    @Medidas    dbo.TVP_PedidoMedida  READONLY,
    @id_pedido  INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;

    IF NOT EXISTS (SELECT 1 FROM @Items)
        THROW 50040, 'El pedido debe tener al menos un item (ventana, mampara, vidrio suelto o caja).', 1;

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_ped;

        INSERT INTO dbo.pedidos (id_cliente, id_usuario, fecha, estado, total)
        VALUES (@id_cliente, @id_usuario, ISNULL(@fecha, dbo.fn_hora_peru()), 'PENDIENTE', 0);
        SET @id_pedido = CONVERT(INT, SCOPE_IDENTITY());

        -- items en una sola sentencia; MERGE permite devolver el mapeo id_temp -> id real
        DECLARE @MapItems TABLE (id_temp INT PRIMARY KEY, id_item INT);

        MERGE dbo.pedido_item AS tgt
        USING @Items AS src
        ON 1 = 0
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (id_pedido, tipo, descripcion, estado,
                    precio_materiales, costo_extra, mano_obra, total, id_modelo)
            VALUES (@id_pedido, src.tipo, src.etiqueta, 'PENDIENTE',
                    src.precio_materiales, src.costo_extra, src.mano_obra, src.total, src.id_modelo)
        OUTPUT inserted.id_item, src.id_temp INTO @MapItems (id_item, id_temp);

        -- inventario: solo las lineas que usan o cortan una pieza se resuelven una por una
        DECLARE @id_pieza INT, @accion NVARCHAR(20),
                @anchoD DECIMAL(10,2), @altoD DECIMAL(10,2), @largoD DECIMAL(10,2);

        DECLARE cur_det CURSOR LOCAL FAST_FORWARD FOR
            SELECT id_pieza, accion, ancho_cm, alto_cm, largo_cm
            FROM @Detalles
            WHERE accion IN ('CORTA_PIEZA','USA_EXISTENTE')
            ORDER BY id_temp;
        OPEN cur_det;
        FETCH NEXT FROM cur_det INTO @id_pieza, @accion, @anchoD, @altoD, @largoD;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            IF @accion = 'CORTA_PIEZA'
                EXEC dbo.sp_inv_cortar_pieza
                     @id_pieza    = @id_pieza,
                     @ancho_corte = @anchoD,
                     @alto_corte  = @altoD,
                     @largo_corte = @largoD,
                     @id_usuario  = @id_usuario,
                     @id_pedido   = @id_pedido;
            ELSE
                EXEC dbo.sp_inv_cambiar_estado_pieza
                     @id_pieza   = @id_pieza,
                     @estado     = 'VENDIDA',
                     @id_usuario = @id_usuario,
                     @id_pedido  = @id_pedido;

            FETCH NEXT FROM cur_det INTO @id_pieza, @accion, @anchoD, @altoD, @largoD;
        END
        CLOSE cur_det; DEALLOCATE cur_det;

        -- detalles en una sola sentencia (COMPRA_NUEVA deja id_pieza NULL)
        DECLARE @MapDetalles TABLE (id_temp INT PRIMARY KEY, id_detalle INT);

        MERGE dbo.pedido_detalle AS tgt
        USING (
            SELECT src.id_temp, mi.id_item, src.id_variante, src.accion, src.id_pieza,
                   src.cantidad_cajas, src.ancho_cm, src.alto_cm, src.largo_cm,
                   pv.precio_unitario, src.subtotal
            FROM @Detalles src
            INNER JOIN @MapItems mi ON mi.id_temp = src.id_item_temp
            LEFT JOIN dbo.producto_variante pv ON pv.id_variante = src.id_variante
        ) AS s
        ON 1 = 0
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (id_item, id_variante, accion, id_pieza, estado,
                    cantidad_cajas, ancho_cm, alto_cm, largo_cm,
                    precio_unitario_aplicado, subtotal)
            VALUES (s.id_item, s.id_variante, s.accion, s.id_pieza, 'ACTIVO',
                    s.cantidad_cajas, s.ancho_cm, s.alto_cm, s.largo_cm,
                    s.precio_unitario, s.subtotal)
        OUTPUT inserted.id_detalle, s.id_temp INTO @MapDetalles (id_detalle, id_temp);

        -- medidas crudas (para el proveedor)
        INSERT INTO dbo.pedido_detalle_medida (id_detalle, etiqueta, valor_cm)
        SELECT md.id_detalle, m.etiqueta, m.valor_cm
        FROM @Medidas m
        INNER JOIN @MapDetalles md ON md.id_temp = m.id_detalle_temp;

        UPDATE dbo.pedidos
        SET total = (SELECT ISNULL(SUM(total), 0) FROM dbo.pedido_item WHERE id_pedido = @id_pedido)
        WHERE id_pedido = @id_pedido;

    IF @tran_externa = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_ped;
        THROW;
    END CATCH
END
GO
IF OBJECT_ID(N'dbo.sp_ped_item_roto', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_item_roto;
GO


-- ------------------------------------------------------------
-- frmPedidoUnitario: item roto / cancelar item / terminar pedido
-- ------------------------------------------------------------

-- Marca como rota una linea (detalle) del pedido: la pieza usada pasa a DEFECTUOSA,
-- la linea vieja queda REEMPLAZADO y se crea una nueva linea ACTIVA con el mismo
-- material/medidas/precio, recalculando la accion segun el stock disponible.
CREATE PROCEDURE dbo.sp_ped_item_roto
    @id_detalle INT,
    @id_usuario INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;

    DECLARE @id_item INT, @id_pedido INT, @id_variante INT, @id_pieza INT,
            @estado NVARCHAR(15),
            @ancho DECIMAL(10,2), @alto DECIMAL(10,2), @largo DECIMAL(10,2),
            @cajas INT, @precio DECIMAL(10,2), @subtotal DECIMAL(10,2);

    SELECT @id_item = id_item, @id_variante = id_variante, @id_pieza = id_pieza,
           @estado = estado, @ancho = ancho_cm, @alto = alto_cm, @largo = largo_cm,
           @cajas = cantidad_cajas, @precio = precio_unitario_aplicado, @subtotal = subtotal
    FROM dbo.pedido_detalle
    WHERE id_detalle = @id_detalle;

    IF @id_item IS NULL
        THROW 50050, 'El detalle indicado no existe.', 1;
    IF @estado <> 'ACTIVO'
        THROW 50051, 'Solo se puede marcar como roto un detalle activo.', 1;
    -- Solo tiene sentido romper algo que ya salio del inventario (tiene pieza asociada)
    IF @id_pieza IS NULL
        THROW 50052, 'Solo se puede marcar como roto un material que ya esta registrado en el inventario.', 1;

    SELECT @id_pedido = id_pedido FROM dbo.pedido_item WHERE id_item = @id_item;

    DECLARE @id_nuevo INT = NULL, @accion_nueva NVARCHAR(20) = 'COMPRA_NUEVA',
            @pieza_nueva INT = NULL, @pieza_final INT = NULL;

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_roto;

        -- 1) La pieza usada en la linea rota queda DEFECTUOSA
        IF @id_pieza IS NOT NULL
            EXEC dbo.sp_inv_cambiar_estado_pieza
                 @id_pieza    = @id_pieza,
                 @estado      = 'DEFECTUOSA',
                 @id_usuario  = @id_usuario,
                 @id_pedido   = @id_pedido,
                 @observacion = 'Pieza rota durante el pedido';

        -- 2) La linea vieja queda REEMPLAZADA
        UPDATE dbo.pedido_detalle SET estado = 'REEMPLAZADO' WHERE id_detalle = @id_detalle;

        -- 3) Recalcular accion de la nueva linea segun stock (mismo criterio que sp_ped_registrar)
        IF @cajas IS NULL AND (@ancho IS NOT NULL OR @largo IS NOT NULL)
        BEGIN
            SELECT TOP 1 @pieza_nueva = id_pieza
            FROM dbo.inventario_piezas
            WHERE id_variante = @id_variante AND estado = 'DISPONIBLE'
              AND ( (@largo IS NOT NULL AND largo_cm >= @largo)
                 OR (@ancho IS NOT NULL AND @alto IS NOT NULL AND
                     ( (ancho_cm >= @ancho AND alto_cm >= @alto)
                    OR (ancho_cm >= @alto  AND alto_cm >= @ancho) )) )
            ORDER BY CASE WHEN ancho_cm IS NULL THEN largo_cm ELSE ancho_cm * alto_cm END, id_pieza;

            IF @pieza_nueva IS NOT NULL
            BEGIN
                DECLARE @p_ancho DECIMAL(10,2), @p_alto DECIMAL(10,2), @p_largo DECIMAL(10,2);
                SELECT @p_ancho = ancho_cm, @p_alto = alto_cm, @p_largo = largo_cm
                FROM dbo.inventario_piezas WHERE id_pieza = @pieza_nueva;

                IF @largo IS NOT NULL
                    SET @accion_nueva = CASE WHEN @p_largo BETWEEN @largo - 0.01 AND @largo + 0.01
                                             THEN 'USA_EXISTENTE' ELSE 'CORTA_PIEZA' END;
                ELSE
                    SET @accion_nueva = CASE
                        WHEN (ABS(@p_ancho - @ancho) <= 0.01 AND ABS(@p_alto - @alto) <= 0.01)
                          OR (ABS(@p_ancho - @alto)  <= 0.01 AND ABS(@p_alto - @ancho) <= 0.01)
                        THEN 'USA_EXISTENTE' ELSE 'CORTA_PIEZA' END;

                SET @pieza_final = @pieza_nueva;

                IF @accion_nueva = 'CORTA_PIEZA'
                    EXEC dbo.sp_inv_cortar_pieza
                         @id_pieza    = @pieza_nueva,
                         @ancho_corte = @ancho,
                         @alto_corte  = @alto,
                         @largo_corte = @largo,
                         @id_usuario  = @id_usuario,
                         @id_pedido   = @id_pedido;
                ELSE
                    EXEC dbo.sp_inv_cambiar_estado_pieza
                         @id_pieza   = @pieza_nueva,
                         @estado     = 'VENDIDA',
                         @id_usuario = @id_usuario,
                         @id_pedido  = @id_pedido;
            END
        END

        -- 4) Nueva linea ACTIVA que reemplaza a la rota
        INSERT INTO dbo.pedido_detalle (id_item, id_variante, accion, id_pieza, estado, id_detalle_origen,
                                         cantidad_cajas, ancho_cm, alto_cm, largo_cm,
                                         precio_unitario_aplicado, subtotal)
        VALUES (@id_item, @id_variante, @accion_nueva, @pieza_final, 'ACTIVO', @id_detalle,
                @cajas, @ancho, @alto, @largo, @precio, @subtotal);
        SET @id_nuevo = CONVERT(INT, SCOPE_IDENTITY());

        -- 5) El item vuelve a quedar PENDIENTE de atender
        UPDATE dbo.pedido_item SET estado = 'PENDIENTE' WHERE id_item = @id_item;

    IF @tran_externa = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_roto;
        THROW;
    END CATCH

    SELECT @id_nuevo AS id_detalle, @accion_nueva AS accion, @pieza_final AS id_pieza;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_cancelar_item', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_cancelar_item;
GO


-- Cancela un item completo del pedido: sus detalles quedan CANCELADO, libera las
-- piezas RESERVADA ligadas y recalcula el total del pedido.
CREATE PROCEDURE dbo.sp_ped_cancelar_item
    @id_item    INT,
    @id_usuario INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @tran_externa BIT = CASE WHEN @@TRANCOUNT > 0 THEN 1 ELSE 0 END;

    DECLARE @id_pedido INT, @estado NVARCHAR(15);
    SELECT @id_pedido = id_pedido, @estado = estado FROM dbo.pedido_item WHERE id_item = @id_item;

    IF @id_pedido IS NULL
        THROW 50060, 'El item indicado no existe.', 1;
    IF @estado = 'CANCELADO'
        THROW 50061, 'El item ya esta cancelado.', 1;

    DECLARE @id_pieza INT;

    BEGIN TRY
    IF @tran_externa = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION sp_cancel_item;

        DECLARE cur_piezas CURSOR LOCAL FAST_FORWARD FOR
            SELECT pd.id_pieza
            FROM dbo.pedido_detalle pd
            INNER JOIN dbo.inventario_piezas ip ON ip.id_pieza = pd.id_pieza
            WHERE pd.id_item = @id_item AND pd.estado = 'ACTIVO' AND ip.estado = 'RESERVADA';
        OPEN cur_piezas;
        FETCH NEXT FROM cur_piezas INTO @id_pieza;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.sp_inv_cambiar_estado_pieza
                 @id_pieza    = @id_pieza,
                 @estado      = 'DISPONIBLE',
                 @id_usuario  = @id_usuario,
                 @id_pedido   = @id_pedido,
                 @observacion = 'Pedido cancelado';
            FETCH NEXT FROM cur_piezas INTO @id_pieza;
        END
        CLOSE cur_piezas; DEALLOCATE cur_piezas;

        UPDATE dbo.pedido_detalle SET estado = 'CANCELADO'
        WHERE id_item = @id_item AND estado = 'ACTIVO';

        UPDATE dbo.pedido_item SET estado = 'CANCELADO' WHERE id_item = @id_item;

        UPDATE dbo.pedidos
        SET total = (SELECT ISNULL(SUM(total), 0) FROM dbo.pedido_item
                     WHERE id_pedido = @id_pedido AND estado <> 'CANCELADO')
        WHERE id_pedido = @id_pedido;

        -- Si ya no queda ningun item activo, el pedido completo queda cancelado
        IF NOT EXISTS (SELECT 1 FROM dbo.pedido_item
                       WHERE id_pedido = @id_pedido AND estado <> 'CANCELADO')
            UPDATE dbo.pedidos SET estado = 'CANCELADO' WHERE id_pedido = @id_pedido;

    IF @tran_externa = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (XACT_STATE() = 1 AND @tran_externa = 0)
            ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1
            ROLLBACK TRANSACTION sp_cancel_item;
        THROW;
    END CATCH
END
GO
IF OBJECT_ID(N'dbo.sp_ped_cancelar_pedido', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_cancelar_pedido;
GO


-- Cancela TODOS los items activos del pedido reutilizando sp_ped_cancelar_item
-- (liberando piezas RESERVADA y recalculando el total). Deja el pedido CANCELADO.
CREATE PROCEDURE dbo.sp_ped_cancelar_pedido
    @id_pedido  INT,
    @id_usuario INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.pedidos WHERE id_pedido = @id_pedido)
        THROW 50090, 'El pedido indicado no existe.', 1;

    DECLARE @id_item INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE cur_items CURSOR LOCAL FAST_FORWARD FOR
            SELECT id_item FROM dbo.pedido_item
            WHERE id_pedido = @id_pedido AND estado <> 'CANCELADO'
            ORDER BY id_item;
        OPEN cur_items;
        FETCH NEXT FROM cur_items INTO @id_item;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC dbo.sp_ped_cancelar_item @id_item = @id_item, @id_usuario = @id_usuario;
            FETCH NEXT FROM cur_items INTO @id_item;
        END
        CLOSE cur_items; DEALLOCATE cur_items;

        -- Salvaguarda por si el pedido no tenia items
        IF NOT EXISTS (SELECT 1 FROM dbo.pedido_item
                       WHERE id_pedido = @id_pedido AND estado <> 'CANCELADO')
            UPDATE dbo.pedidos SET estado = 'CANCELADO' WHERE id_pedido = @id_pedido;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO
IF OBJECT_ID(N'dbo.sp_ped_recalcular_estados', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_recalcular_estados;
GO


-- Recalcula el estado de los items de un pedido: un item PENDIENTE pasa a EN_PROCESO
-- cuando TODOS sus detalles activos ya estan a mano (pieza en inventario o compra ya
-- ingresada). Solo los items EN_PROCESO pueden completarse.
CREATE PROCEDURE dbo.sp_ped_recalcular_estados
    @id_pedido INT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE pi
    SET estado = 'EN_PROCESO'
    FROM dbo.pedido_item pi
    WHERE pi.id_pedido = @id_pedido
      AND pi.estado = 'PENDIENTE'
      AND EXISTS (SELECT 1 FROM dbo.pedido_detalle pd
                  WHERE pd.id_item = pi.id_item AND pd.estado = 'ACTIVO')
      AND NOT EXISTS (SELECT 1 FROM dbo.pedido_detalle pd
                      WHERE pd.id_item = pi.id_item AND pd.estado = 'ACTIVO'
                        AND pd.id_pieza IS NULL AND pd.id_compra_detalle IS NULL);
END
GO
IF OBJECT_ID(N'dbo.sp_ped_terminar_item', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_terminar_item;
GO


-- Termina UN item del pedido (solo si esta EN_PROCESO, es decir con todo a mano).
CREATE PROCEDURE dbo.sp_ped_terminar_item
    @id_item    INT,
    @id_usuario INT = NULL,
    @fecha      DATETIME2 = NULL   -- la fecha la envia la aplicacion
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @id_pedido INT, @estado NVARCHAR(15);
    SELECT @id_pedido = id_pedido, @estado = estado FROM dbo.pedido_item WHERE id_item = @id_item;

    IF @id_pedido IS NULL
        THROW 50080, 'El item indicado no existe.', 1;
    IF @estado = 'CANCELADO'
        THROW 50081, 'El item esta cancelado.', 1;
    IF @estado = 'COMPLETADO'
        THROW 50082, 'El item ya esta completado.', 1;

    EXEC dbo.sp_ped_recalcular_estados @id_pedido = @id_pedido;

    SELECT @estado = estado FROM dbo.pedido_item WHERE id_item = @id_item;
    IF @estado <> 'EN_PROCESO'
        THROW 50083, 'No se puede completar el item: aun faltan materiales en inventario.', 1;

    UPDATE dbo.pedido_item SET estado = 'COMPLETADO' WHERE id_item = @id_item;

    -- Si ya no queda ningun item pendiente o en proceso, el pedido queda terminado
    IF NOT EXISTS (SELECT 1 FROM dbo.pedido_item
                   WHERE id_pedido = @id_pedido AND estado IN ('PENDIENTE','EN_PROCESO'))
        UPDATE dbo.pedidos SET fecha_termino = ISNULL(@fecha, dbo.fn_hora_peru()) WHERE id_pedido = @id_pedido;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_terminar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_terminar;
GO


-- Marca todo el pedido como terminado (entregado/instalado). Es independiente del pago.
CREATE PROCEDURE dbo.sp_ped_terminar
    @id_pedido  INT,
    @id_usuario INT = NULL,
    @fecha      DATETIME2 = NULL   -- la fecha la envia la aplicacion
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.pedidos WHERE id_pedido = @id_pedido)
        THROW 50070, 'El pedido indicado no existe.', 1;

    EXEC dbo.sp_ped_recalcular_estados @id_pedido = @id_pedido;

    IF EXISTS (SELECT 1 FROM dbo.pedido_item
               WHERE id_pedido = @id_pedido AND estado = 'PENDIENTE')
        THROW 50071, 'No se puede terminar el pedido: hay items cuyos materiales aun no estan en inventario.', 1;

    UPDATE dbo.pedido_item SET estado = 'COMPLETADO'
    WHERE id_pedido = @id_pedido AND estado = 'EN_PROCESO';

    UPDATE dbo.pedidos SET fecha_termino = ISNULL(@fecha, dbo.fn_hora_peru())
    WHERE id_pedido = @id_pedido;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_combo_colores_aluminio', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_combo_colores_aluminio;
GO


-- ------------------------------------------------------------
-- Combos de frmRegistrarPedido: aluminio (color -> tipo, en cascada)
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_combo_colores_aluminio
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DISTINCT color
    FROM dbo.productos
    WHERE categoria = 'ALUMINIO' AND activo = 1 AND color IS NOT NULL
    ORDER BY color;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_combo_tipos_aluminio', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_combo_tipos_aluminio;
GO


CREATE PROCEDURE dbo.sp_ped_combo_tipos_aluminio
    @color NVARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DISTINCT tipo
    FROM dbo.productos
    WHERE categoria = 'ALUMINIO' AND color = @color AND activo = 1
    ORDER BY tipo;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_combo_colores_vidrio', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_combo_colores_vidrio;
GO


-- ------------------------------------------------------------
-- Combos de frmRegistrarPedido: vidrio.
-- El vidrio se identifica por la combinacion tipo + color + espesor:
-- tipo  (COLOR, ESPEJO, FIGURA...) y color (INCOLORO, AZUL...)
-- salen de productos.tipo y productos.color.
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_combo_colores_vidrio
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DISTINCT tipo AS color_vidrio
    FROM dbo.productos
    WHERE categoria = 'VIDRIO' AND activo = 1
    ORDER BY tipo;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_combo_espesores_vidrio', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_combo_espesores_vidrio;
GO


CREATE PROCEDURE dbo.sp_ped_combo_espesores_vidrio
    @tipo  NVARCHAR(50),
    @color NVARCHAR(30)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DISTINCT c.espesor_cm
    FROM dbo.producto_variante pv
    INNER JOIN dbo.productos p       ON p.id_producto = pv.id_producto
    INNER JOIN dbo.caracteristicas c ON c.id_caracteristica = pv.id_caracteristica
    WHERE p.categoria = 'VIDRIO' AND p.tipo = @tipo
      AND ISNULL(p.color, '') = ISNULL(@color, '') AND p.activo = 1
    ORDER BY c.espesor_cm;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_espesores_por_producto', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_espesores_por_producto;
GO


-- ------------------------------------------------------------
-- Espesores de un producto concreto (se elige el producto con
-- frmListadoProductos y de ahi salen sus espesores disponibles).
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_espesores_por_producto
    @id_producto INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT DISTINCT c.espesor_cm
    FROM dbo.producto_variante pv
    INNER JOIN dbo.caracteristicas c ON c.id_caracteristica = pv.id_caracteristica
    WHERE pv.id_producto = @id_producto AND c.espesor_cm IS NOT NULL
    ORDER BY c.espesor_cm;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_resolver_variante_producto', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_resolver_variante_producto;
GO


-- ------------------------------------------------------------
-- Resolver la variante exacta (id_variante + precio) de un producto
-- segun el espesor elegido. Es lo que va dentro del TVP_PedidoDetalle.
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_resolver_variante_producto
    @id_producto INT,
    @espesor_cm  DECIMAL(6,2)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 pv.id_variante, pv.precio_unitario, pv.unidad_costo
    FROM dbo.producto_variante pv
    INNER JOIN dbo.caracteristicas c ON c.id_caracteristica = pv.id_caracteristica
    WHERE pv.id_producto = @id_producto AND c.espesor_cm = @espesor_cm;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_resolver_variante_vidrio', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_resolver_variante_vidrio;
GO


-- ------------------------------------------------------------
-- Resolver la variante exacta (id_variante + precio) una vez elegidos
-- todos los combos. Esto es lo que va dentro del TVP_PedidoDetalle.
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_resolver_variante_vidrio
    @tipo       NVARCHAR(50),
    @color      NVARCHAR(30),
    @espesor_cm DECIMAL(6,2)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 pv.id_variante, pv.precio_unitario, pv.unidad_costo
    FROM dbo.producto_variante pv
    INNER JOIN dbo.productos p       ON p.id_producto = pv.id_producto
    INNER JOIN dbo.caracteristicas c ON c.id_caracteristica = pv.id_caracteristica
    WHERE p.categoria = 'VIDRIO' AND p.tipo = @tipo
      AND ISNULL(p.color, '') = ISNULL(@color, '')
      AND c.espesor_cm = @espesor_cm AND p.activo = 1;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_resolver_variante_aluminio', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_resolver_variante_aluminio;
GO


CREATE PROCEDURE dbo.sp_ped_resolver_variante_aluminio
    @color NVARCHAR(30),
    @tipo  NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 pv.id_variante, pv.precio_unitario, pv.unidad_costo
    FROM dbo.producto_variante pv
    INNER JOIN dbo.productos p ON p.id_producto = pv.id_producto
    WHERE p.categoria = 'ALUMINIO' AND p.color = @color AND p.tipo = @tipo AND p.activo = 1;
END
GO
IF OBJECT_ID(N'dbo.sp_ped_tarifa_sugerida', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_ped_tarifa_sugerida;
GO


-- ------------------------------------------------------------
-- Sugerencia de "Extras" (aluminio + silicona) segun el perimetro
-- de la ventana. Solo precarga el campo; el usuario lo puede editar.
-- ------------------------------------------------------------
CREATE PROCEDURE dbo.sp_ped_tarifa_sugerida
    @perimetro_cm DECIMAL(10,2)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 costo_aluminio, costo_silicona
    FROM dbo.tarifas_ventana
    WHERE @perimetro_cm >= perimetro_min_cm AND @perimetro_cm <= perimetro_max_cm;
END
GO

-- ============================================================
-- Procedimientos del modulo de CLIENTES
-- (incluye las versiones mas recientes de la ficha comercial)
-- ============================================================

-- INICIO ACTUALIZACION CLIENTES
IF COL_LENGTH('dbo.clientes','version_cliente') IS NULL
    ALTER TABLE dbo.clientes ADD version_cliente ROWVERSION NOT NULL;
IF COL_LENGTH('dbo.clientes','tipo_persona') IS NULL
    ALTER TABLE dbo.clientes ADD tipo_persona NVARCHAR(10) NULL;
IF COL_LENGTH('dbo.clientes','tipo_documento') IS NULL
    ALTER TABLE dbo.clientes ADD tipo_documento NVARCHAR(15) NULL;
GO

-- Los registros anteriores quedan sin clasificar y mantienen sus datos.
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.clientes') AND name = 'CK_clientes_identificacion')
    ALTER TABLE dbo.clientes WITH CHECK ADD CONSTRAINT CK_clientes_identificacion CHECK (
        (tipo_persona IS NULL AND tipo_documento IS NULL)
        OR (tipo_persona IS NOT NULL AND tipo_documento IS NOT NULL AND (
            (tipo_persona = N'NATURAL' AND tipo_documento IN (N'DNI',N'RUC',N'SIN DOCUMENTO'))
            OR (tipo_persona = N'JURIDICA' AND tipo_documento = N'RUC'))));
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.clientes') AND name = 'CK_clientes_documento')
    ALTER TABLE dbo.clientes WITH CHECK ADD CONSTRAINT CK_clientes_documento CHECK (
        tipo_documento IS NULL
        OR (tipo_documento = N'SIN DOCUMENTO' AND documento IS NULL)
        OR (tipo_documento IN (N'DNI',N'RUC') AND documento IS NOT NULL
            AND documento COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^0-9]%'
            AND DATALENGTH(documento) = CASE WHEN tipo_documento = N'DNI' THEN 16 ELSE 22 END
            AND (tipo_documento <> N'RUC'
                OR (tipo_persona = N'JURIDICA' AND LEFT(documento,2) = N'20')
                OR (tipo_persona = N'NATURAL' AND LEFT(documento,2) IN (N'10',N'15')))));
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('dbo.clientes') AND name = 'UX_clientes_documento')
    CREATE UNIQUE INDEX UX_clientes_documento ON dbo.clientes(tipo_documento,documento)
    WHERE tipo_documento IS NOT NULL AND documento IS NOT NULL;
GO
IF OBJECT_ID(N'dbo.sp_cli_listar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_listar;
GO


CREATE PROCEDURE dbo.sp_cli_listar
    @texto NVARCHAR(150) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @texto = NULLIF(LTRIM(RTRIM(@texto)), N'');
    DECLARE @patron NVARCHAR(604);
    SET @patron = N'%' + REPLACE(REPLACE(REPLACE(REPLACE(
        @texto, N'\', N'\\'), N'%', N'\%'), N'_', N'\_'), N'[', N'\[') + N'%';
    SELECT id_cliente, nombre, documento, telefono, direccion, version_cliente,
           CASE tipo_persona WHEN N'NATURAL' THEN N'Natural' WHEN N'JURIDICA' THEN N'Jurídica' ELSE N'Por clasificar' END AS tipo_persona,
           COALESCE(tipo_documento,N'Por clasificar') AS tipo_documento
    FROM dbo.clientes
    WHERE @texto IS NULL
       OR nombre LIKE @patron ESCAPE N'\'
       OR documento LIKE @patron ESCAPE N'\'
       OR telefono LIKE @patron ESCAPE N'\'
    ORDER BY nombre, id_cliente;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_obtener', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_obtener;
GO


CREATE PROCEDURE dbo.sp_cli_obtener
    @id_cliente INT
AS
BEGIN
    SET NOCOUNT ON;
    IF @id_cliente IS NULL OR @id_cliente <= 0
        THROW 50101, 'Seleccione un cliente valido.', 1;
    SELECT id_cliente, nombre, documento, telefono, direccion, version_cliente,
           tipo_persona, tipo_documento
    FROM dbo.clientes WHERE id_cliente = @id_cliente;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_guardar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_guardar;
GO


CREATE PROCEDURE dbo.sp_cli_guardar
    @id_cliente INT = 0,
    @nombre NVARCHAR(MAX),
    @documento NVARCHAR(MAX) = NULL,
    @telefono NVARCHAR(MAX) = NULL,
    @direccion NVARCHAR(MAX) = NULL,
    @version_original VARBINARY(8) = NULL,
    @tipo_persona NVARCHAR(MAX) = NULL,
    @tipo_documento NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @documento = NULLIF(LTRIM(RTRIM(@documento)), N'');
    SET @telefono = NULLIF(LTRIM(RTRIM(@telefono)), N'');
    SET @direccion = NULLIF(LTRIM(RTRIM(@direccion)), N'');
    SET @tipo_persona = UPPER(NULLIF(LTRIM(RTRIM(@tipo_persona)), N''));
    SET @tipo_documento = UPPER(NULLIF(LTRIM(RTRIM(@tipo_documento)), N''));
    IF @id_cliente IS NULL OR @id_cliente < 0
        THROW 50101, 'El ID del cliente no es valido.', 1;
    IF @nombre IS NULL
        THROW 50102, 'Ingrese el nombre del cliente.', 1;
    IF DATALENGTH(@nombre) > 300
        THROW 50103, 'El nombre admite hasta 150 caracteres.', 1;
    IF DATALENGTH(@documento) > 40
        THROW 50104, 'El documento admite hasta 20 caracteres.', 1;
    IF DATALENGTH(@telefono) > 40
        THROW 50105, 'El telefono admite hasta 20 caracteres.', 1;
    IF DATALENGTH(@direccion) > 510
        THROW 50106, 'La direccion admite hasta 255 caracteres.', 1;
    IF @telefono IS NOT NULL AND (
        @telefono COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9+() -]%'
        OR CHARINDEX(N'+', SUBSTRING(@telefono,2,20)) > 0
        OR LEN(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(@telefono,N' ',N''),N'+',N''),N'(',N''),N')',N''),N'-',N'')) NOT BETWEEN 7 AND 15)
        THROW 50110, 'El telefono debe contener entre 7 y 15 digitos. El + solo se permite al inicio.', 1;
    IF @telefono IS NOT NULL AND (
        LEN(@telefono)-LEN(REPLACE(@telefono,N'(',N'')) <> LEN(@telefono)-LEN(REPLACE(@telefono,N')',N''))
        OR LEN(@telefono)-LEN(REPLACE(@telefono,N'(',N'')) > 1
        OR (CHARINDEX(N'(',@telefono) > 0 AND CHARINDEX(N'(',@telefono) > CHARINDEX(N')',@telefono)))
        THROW 50110, 'Revise los parentesis del telefono; se permite un par alrededor del codigo de area.', 1;
    IF @id_cliente > 0 AND (@version_original IS NULL OR DATALENGTH(@version_original) <> 8)
        THROW 50109, 'Recargue el cliente antes de guardar sus cambios.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;
        IF @id_cliente > 0
        BEGIN
            DECLARE @version_actual BINARY(8);
            SELECT @version_actual = version_cliente
            FROM dbo.clientes WITH (UPDLOCK, HOLDLOCK)
            WHERE id_cliente = @id_cliente;
            IF @version_actual IS NULL
                THROW 50107, 'El cliente ya no existe. Actualice el listado.', 1;
            IF @version_actual <> @version_original
                THROW 50109, 'Otro trabajador modifico este cliente. Presione Recargar y revise los datos antes de guardar.', 1;
            IF @tipo_persona IS NULL AND @tipo_documento IS NULL
                SELECT @tipo_persona = tipo_persona, @tipo_documento = tipo_documento
                FROM dbo.clientes WHERE id_cliente = @id_cliente;
        END;

        IF NOT ((@tipo_persona IS NULL AND @tipo_documento IS NULL)
            OR (@tipo_persona IS NOT NULL AND @tipo_documento IS NOT NULL AND (
                (@tipo_persona = N'NATURAL' AND @tipo_documento IN (N'DNI',N'RUC',N'SIN DOCUMENTO'))
                OR (@tipo_persona = N'JURIDICA' AND @tipo_documento = N'RUC'))))
            THROW 50113, 'Seleccione un tipo de persona y documento compatibles. La persona juridica requiere RUC.', 1;
        IF @tipo_documento = N'SIN DOCUMENTO' AND @documento IS NOT NULL
            THROW 50114, 'Deje el numero vacio si selecciona Sin documento.', 1;
        IF @tipo_documento IN (N'DNI',N'RUC') AND (
            @documento IS NULL OR @documento COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9]%'
            OR DATALENGTH(@documento) <> CASE WHEN @tipo_documento = N'DNI' THEN 16 ELSE 22 END)
            THROW 50114, 'Ingrese 8 digitos para DNI u 11 digitos para RUC, sin espacios ni letras.', 1;
        IF @tipo_documento = N'RUC' AND (
            (@tipo_persona = N'JURIDICA' AND LEFT(@documento,2) <> N'20')
            OR (@tipo_persona = N'NATURAL' AND LEFT(@documento,2) NOT IN (N'10',N'15')))
            THROW 50114, 'El RUC debe empezar por 20 para persona juridica, o por 10 o 15 para natural.', 1;

        IF @documento IS NOT NULL AND EXISTS (
            SELECT 1 FROM dbo.clientes WITH (UPDLOCK,HOLDLOCK)
            WHERE LTRIM(RTRIM(documento)) = @documento AND id_cliente <> @id_cliente
              AND (@tipo_documento IS NULL OR tipo_documento IS NULL OR tipo_documento = @tipo_documento))
            THROW 50115, 'El documento ya pertenece a otro cliente. Busque el registro existente.', 1;

        IF @id_cliente = 0
        BEGIN
            INSERT INTO dbo.clientes (nombre, documento, telefono, direccion, tipo_persona, tipo_documento)
            VALUES (@nombre, @documento, @telefono, @direccion, @tipo_persona, @tipo_documento);
            SET @id_cliente = CONVERT(INT, SCOPE_IDENTITY());
        END
        ELSE
            UPDATE dbo.clientes
            SET nombre = @nombre, documento = @documento,
                telefono = @telefono, direccion = @direccion,
                tipo_persona = @tipo_persona, tipo_documento = @tipo_documento
            WHERE id_cliente = @id_cliente;
        COMMIT TRANSACTION;
        SELECT @id_cliente AS id_cliente;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601,2627)
            THROW 50115, 'El documento ya pertenece a otro cliente. Busque el registro existente.', 1;
        THROW;
    END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_tiene_pedidos', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_tiene_pedidos;
GO


CREATE PROCEDURE dbo.sp_cli_tiene_pedidos
    @id_cliente INT
AS
BEGIN
    SET NOCOUNT ON;
    IF @id_cliente IS NULL OR @id_cliente <= 0
        THROW 50101, 'Seleccione un cliente valido.', 1;
    SELECT CONVERT(BIT, CASE WHEN EXISTS (
        SELECT 1 FROM dbo.pedidos WHERE id_cliente = @id_cliente)
        THEN 1 ELSE 0 END) AS tiene_pedidos;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_eliminar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_eliminar;
GO


CREATE PROCEDURE dbo.sp_cli_eliminar
    @id_cliente INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @id_cliente IS NULL OR @id_cliente <= 0
        THROW 50101, 'Seleccione un cliente valido.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (
            SELECT 1 FROM dbo.clientes WITH (XLOCK, HOLDLOCK)
            WHERE id_cliente = @id_cliente)
            THROW 50107, 'El cliente ya no existe. Actualice el listado.', 1;
        IF EXISTS (
            SELECT 1 FROM dbo.pedidos WITH (UPDLOCK, HOLDLOCK)
            WHERE id_cliente = @id_cliente)
            THROW 50108, 'El cliente tiene pedidos y no se puede eliminar. Su historial debe conservarse.', 1;
        DELETE FROM dbo.clientes WHERE id_cliente = @id_cliente;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_documento_coincidente', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_documento_coincidente;
GO


CREATE PROCEDURE dbo.sp_cli_documento_coincidente
    @documento NVARCHAR(20),
    @id_excluir INT = 0,
    @tipo_documento NVARCHAR(15) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @documento = NULLIF(LTRIM(RTRIM(@documento)), N'');
    SET @tipo_documento = UPPER(NULLIF(LTRIM(RTRIM(@tipo_documento)), N''));
    IF @id_excluir IS NULL OR @id_excluir < 0
        THROW 50101, 'El ID del cliente no es valido.', 1;
    SELECT id_cliente, nombre
    FROM dbo.clientes
    WHERE @documento IS NOT NULL AND LTRIM(RTRIM(documento)) = @documento
      AND id_cliente <> @id_excluir
      AND (@tipo_documento IS NULL OR tipo_documento IS NULL OR tipo_documento = @tipo_documento)
    ORDER BY nombre, id_cliente;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_historial', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_historial;
GO


CREATE PROCEDURE dbo.sp_cli_historial
    @id_cliente INT,
    @estado NVARCHAR(15) = NULL,
    @desde DATE = NULL,
    @hasta DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @id_cliente IS NULL OR @id_cliente <= 0
        THROW 50101, 'Seleccione un cliente valido.', 1;
    SET @estado = NULLIF(LTRIM(RTRIM(@estado)), N'');
    IF @estado IS NOT NULL AND @estado NOT IN ('PENDIENTE','PARCIAL','PAGADO','CANCELADO')
        THROW 50111, 'El estado del pedido no es valido.', 1;
    IF @desde > @hasta
        THROW 50116, 'La fecha Desde no puede ser posterior a Hasta.', 1;

    -- Agrupar cabeceras de pagos ANTES de unirlas: ni detalles ni metodos
    -- multiplican el total del pedido o el dinero registrado.
    SELECT p.id_pedido, p.fecha, p.estado, u.nombre AS vendedor, p.total,
           COALESCE(a.pagado, 0) AS pagado,
           CASE WHEN p.estado = 'CANCELADO' OR p.total <= COALESCE(a.pagado, 0)
                THEN CONVERT(DECIMAL(38,2), 0)
                ELSE p.total - COALESCE(a.pagado, 0) END AS saldo,
           CASE WHEN COALESCE(a.pagado, 0) > p.total
                THEN COALESCE(a.pagado, 0) - p.total
                ELSE CONVERT(DECIMAL(38,2), 0) END AS excedente
    FROM dbo.pedidos p
    INNER JOIN dbo.usuarios u ON u.id_usuario = p.id_usuario
    LEFT JOIN (
        SELECT id_pedido, SUM(CONVERT(DECIMAL(38,2), monto_total)) AS pagado
        FROM dbo.pagos GROUP BY id_pedido
    ) a ON a.id_pedido = p.id_pedido
    WHERE p.id_cliente = @id_cliente AND (@estado IS NULL OR p.estado = @estado)
      AND (@desde IS NULL OR CONVERT(DATE,p.fecha) >= @desde)
      AND (@hasta IS NULL OR CONVERT(DATE,p.fecha) <= @hasta)
    ORDER BY p.fecha DESC, p.id_pedido DESC;
END;
GO
IF OBJECT_ID(N'dbo.sp_cli_pagos_pedido', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_cli_pagos_pedido;
GO


CREATE PROCEDURE dbo.sp_cli_pagos_pedido
    @id_cliente INT,
    @id_pedido INT
AS
BEGIN
    SET NOCOUNT ON;
    IF @id_cliente IS NULL OR @id_cliente <= 0 OR @id_pedido IS NULL OR @id_pedido <= 0
        THROW 50101, 'Seleccione un cliente y un pedido validos.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.pedidos WHERE id_pedido = @id_pedido AND id_cliente = @id_cliente)
        THROW 50112, 'El pedido no pertenece al cliente seleccionado o ya no existe.', 1;
    SELECT p.id_pago, p.fecha, p.monto_total AS total_pago,
           CASE p.tipo
                WHEN N'VUELTO' THEN COALESCE(m.nombre, N'Sin desglose') + N' / vuelto'
                WHEN N'DEVOLUCION' THEN COALESCE(m.nombre, N'Sin desglose') + N' / devolución'
                ELSE COALESCE(m.nombre, N'Sin desglose') END AS metodo,
           COALESCE(d.monto, p.monto_total) AS monto_metodo,
           CASE WHEN c.id_comprobante IS NULL THEN N'Sin comprobante'
                ELSE c.tipo_comprobante + N' ' + c.serie + N'-' + c.numero END AS comprobante
    FROM dbo.pagos p
    LEFT JOIN dbo.detalle_pago d ON d.id_pago = p.id_pago
    LEFT JOIN dbo.metodos_pago m ON m.id_metodo_pago = d.id_metodo_pago
    LEFT JOIN dbo.comprobante_pago c ON c.id_pago = p.id_pago
    WHERE p.id_pedido = @id_pedido
    ORDER BY p.fecha DESC, p.id_pago DESC, d.id_detalle_pago;
END;
GO

-- ============================================================
-- FIN ACTUALIZACION CLIENTES
-- 3) INSERT DE DATOS
-- ============================================================

-- Usuario administrador y mensaje por defecto (esquema base)
IF NOT EXISTS (SELECT 1 FROM dbo.usuarios WHERE nombre = N'admin')
BEGIN
    INSERT INTO dbo.usuarios (nombre, correo, contrasena, pregunta_seguridad, respuesta, rol)
    VALUES ('admin', 'admin@vidrieria.com', '123456', '¿Nombre de tu mascota?', 'firulais', 'ADMINISTRADOR');
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.tipos_mensaje WHERE codigo = N'CERRARSESION')
BEGIN
    INSERT INTO dbo.tipos_mensaje (codigo, titulo, texto)
    VALUES ('CERRARSESION', 'Cerrar sesión', '¿Seguro que deseas cerrar sesión?');
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.tipos_mensaje WHERE codigo = N'CANCELARPEDIDO')
BEGIN
    INSERT INTO dbo.tipos_mensaje (codigo, titulo, texto)
    VALUES ('CANCELARPEDIDO', 'Cancelar pedido', '¿Deseas cancelar el pedido seleccionado?');
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.tipos_mensaje WHERE codigo = N'ITEMROTO')
BEGIN
    INSERT INTO dbo.tipos_mensaje (codigo, titulo, texto)
    VALUES ('ITEMROTO', 'Un item se rompió', '¿Estás seguro de que quieres colocar como roto el item?');
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.metodos_pago)
BEGIN
    INSERT INTO dbo.metodos_pago (nombre)
    VALUES (N'EFECTIVO'), (N'YAPE'), (N'TARJETA'), (N'PLIN');
END
GO

-- ------------------------------------------------------------
-- Roles y permisos: datos
-- (va ANTES de los datos de prueba de inventario, porque ese bloque
--  termina con RETURN y lo que esté después no se ejecutaría)
-- ------------------------------------------------------------

-- Lista de permisos (solo agrega los que falten)
INSERT INTO dbo.tipo_permiso (codigo, nombre, descripcion)
SELECT v.codigo, v.nombre, v.descripcion
FROM (VALUES
    (N'USUARIOS',   N'Gestión de usuarios',  N'Registrar, modificar, eliminar y dar de baja usuarios'),
    (N'PERMISOS',   N'Asignar permisos',     N'Asignar o quitar permisos a los usuarios'),
    (N'CLIENTES',   N'Gestión de clientes',  N'Registrar, modificar y ver el historial de clientes'),
    (N'PRODUCTOS',  N'Gestión de productos', N'Registrar, modificar y dar de baja productos'),
    (N'INVENTARIO', N'Inventario',           N'Ver inventario, piezas, cajas y kardex'),
    (N'COMPRAS',    N'Compras',              N'Registrar y ver compras'),
    (N'PEDIDOS',    N'Pedidos y ventas',     N'Cotizar, registrar pedidos y ver ventas'),
    (N'PAGOS',      N'Pagos',                N'Registrar pagos y comprobantes'),
    (N'REPORTES',   N'Reportes',             N'Ver los reportes del negocio'),
    (N'REGLAS_IMPORTES_PEDIDO', N'Importes recomendados para pedidos', N'Configurar las recomendaciones de extras y mano de obra')
) AS v(codigo, nombre, descripcion)
WHERE NOT EXISTS (SELECT 1 FROM dbo.tipo_permiso t WHERE t.codigo = v.codigo);
GO

-- Permisos por defecto de cada rol
INSERT INTO dbo.rol_permiso (rol, id_tipo)
SELECT r.rol, t.id_tipo
FROM (VALUES
    (N'ADMINISTRADOR', N'USUARIOS'),  (N'ADMINISTRADOR', N'PERMISOS'),
    (N'ADMINISTRADOR', N'CLIENTES'),  (N'ADMINISTRADOR', N'PRODUCTOS'),
    (N'ADMINISTRADOR', N'INVENTARIO'),(N'ADMINISTRADOR', N'COMPRAS'),
    (N'ADMINISTRADOR', N'PEDIDOS'),   (N'ADMINISTRADOR', N'PAGOS'),
    (N'ADMINISTRADOR', N'REPORTES'),
    (N'ADMINISTRADOR', N'REGLAS_IMPORTES_PEDIDO'),
    (N'VENDEDOR', N'CLIENTES'),   (N'VENDEDOR', N'INVENTARIO'),
    (N'VENDEDOR', N'COMPRAS'),    (N'VENDEDOR', N'PEDIDOS'),
    (N'VENDEDOR', N'PAGOS')
) AS r(rol, codigo)
INNER JOIN dbo.tipo_permiso t ON t.codigo = r.codigo
WHERE NOT EXISTS (SELECT 1 FROM dbo.rol_permiso x WHERE x.rol = r.rol AND x.id_tipo = t.id_tipo);
GO

-- Usuarios que todavía no tienen NINGÚN permiso reciben los de su rol
-- (si a alguien ya se le ajustaron sus permisos, no se tocan)
INSERT INTO dbo.permiso (id_usuario, id_tipo)
SELECT u.id_usuario, rp.id_tipo
FROM dbo.usuarios u
INNER JOIN dbo.rol_permiso rp ON rp.rol = u.rol
WHERE NOT EXISTS (SELECT 1 FROM dbo.permiso p WHERE p.id_usuario = u.id_usuario);
GO

-- ------------------------------------------------------------
-- Datos de PRUEBA para el modulo de inventario
-- Solo inserta si la tabla productos esta vacia (no duplica datos)
-- ------------------------------------------------------------
IF EXISTS (SELECT 1 FROM dbo.productos)
BEGIN
    PRINT 'Ya hay productos registrados: no se insertan datos de prueba.';
    RETURN;
END

-- Caracteristicas (espesor del vidrio / medida del tornillo o tarugo)
DECLARE @c_alu INT, @c_tor1 INT, @c_tar1 INT;
INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (NULL, NULL); SET @c_alu  = SCOPE_IDENTITY();
INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (NULL, 2.54); SET @c_tor1 = SCOPE_IDENTITY();
INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (NULL, 0.80); SET @c_tar1 = SCOPE_IDENTITY();

-- Productos
DECLARE @p_u13 INT, @p_tor INT, @p_tar INT;
INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('ALUMINIO',   'U13',      'NEGRO',         'Aluminio U13');           SET @p_u13 = SCOPE_IDENTITY();
INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('ACCESORIO', 'TARUGO',   'PLASTICO',      'Tarugo Plástico');        SET @p_tar = SCOPE_IDENTITY();
INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('ACCESORIO', 'TORNILLO', 'AUTORROSCANTE', 'Tornillo Autorroscante'); SET @p_tor = SCOPE_IDENTITY();

-- Variantes (precio por cm2, por cm lineal o por caja) + stock minimo
DECLARE @v_u13 INT, @v_tor INT, @v_tar INT;
INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES (@p_u13,   @c_alu,  'CM_LINEAL', 0.10,  5); SET @v_u13    = SCOPE_IDENTITY();
INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES (@p_tor,   @c_tor1, 'CAJA',      25.00, 4); SET @v_tor    = SCOPE_IDENTITY();
INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES (@p_tar,   @c_tar1, 'CAJA',      12.50, 4); SET @v_tar    = SCOPE_IDENTITY();

-- Inventario inicial (se registra por los procedimientos para que quede en el kardex)
DECLARE @admin INT = (SELECT TOP 1 id_usuario FROM dbo.usuarios WHERE nombre = 'admin');

EXEC dbo.sp_inv_ingresar_pieza @id_variante = @v_u13,    @largo_cm = 600, @origen = 'INICIAL', @id_usuario = @admin;
EXEC dbo.sp_inv_ingresar_pieza @id_variante = @v_u13,    @largo_cm = 600, @origen = 'INICIAL', @id_usuario = @admin;
EXEC dbo.sp_inv_ingresar_pieza @id_variante = @v_u13,    @largo_cm = 350, @origen = 'INICIAL', @id_usuario = @admin;

EXEC dbo.sp_inv_mover_cajas @id_variante = @v_tor, @tipo = 'ENTRADA', @cantidad = 10, @motivo = 'INICIAL', @id_usuario = @admin;
EXEC dbo.sp_inv_mover_cajas @id_variante = @v_tar, @tipo = 'ENTRADA', @cantidad = 3,  @motivo = 'INICIAL', @id_usuario = @admin;  -- queda bajo el minimo (4)

PRINT 'Datos de prueba de inventario insertados.';
GO

-- ============================================================
-- Catalogo real de vidrios (color, espejo, figura)
-- Precio por pie2: alto_cm * ancho_cm / 900 * precio_unitario
-- Idempotente: cada producto se inserta solo si no existe.
-- ============================================================

DECLARE @e3 INT, @e4 INT, @e55 INT, @e8 INT, @e10 INT;

SELECT @e3  = id_caracteristica FROM dbo.caracteristicas WHERE espesor_cm = 0.30 AND medida_cm IS NULL;
IF @e3 IS NULL BEGIN INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (0.30, NULL); SET @e3 = SCOPE_IDENTITY(); END

SELECT @e4  = id_caracteristica FROM dbo.caracteristicas WHERE espesor_cm = 0.40 AND medida_cm IS NULL;
IF @e4 IS NULL BEGIN INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (0.40, NULL); SET @e4 = SCOPE_IDENTITY(); END

SELECT @e55 = id_caracteristica FROM dbo.caracteristicas WHERE espesor_cm = 0.55 AND medida_cm IS NULL;
IF @e55 IS NULL BEGIN INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (0.55, NULL); SET @e55 = SCOPE_IDENTITY(); END

SELECT @e8  = id_caracteristica FROM dbo.caracteristicas WHERE espesor_cm = 0.80 AND medida_cm IS NULL;
IF @e8 IS NULL BEGIN INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (0.80, NULL); SET @e8 = SCOPE_IDENTITY(); END

SELECT @e10 = id_caracteristica FROM dbo.caracteristicas WHERE espesor_cm = 1.00 AND medida_cm IS NULL;
IF @e10 IS NULL BEGIN INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (1.00, NULL); SET @e10 = SCOPE_IDENTITY(); END

-- ===================== COLOR =====================

DECLARE @p_incoloro INT;
IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='COLOR' AND color='INCOLORO')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','COLOR','INCOLORO','Vidrio Incoloro');
    SET @p_incoloro = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_incoloro, @e3,  'PIE2', 3.50, 0),
        (@p_incoloro, @e4,  'PIE2', 4.00, 0),
        (@p_incoloro, @e55, 'PIE2', 4.80, 0),
        (@p_incoloro, @e8,  'PIE2', 6.80, 0),
        (@p_incoloro, @e10, 'PIE2', 8.00, 0);
END

DECLARE @p_azul INT;
IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='COLOR' AND color='AZUL')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','COLOR','AZUL','Vidrio Color Azul');
    SET @p_azul = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_azul, @e3,  'PIE2', 5.50, 0),
        (@p_azul, @e4,  'PIE2', 6.00, 0),
        (@p_azul, @e55, 'PIE2', 6.80, 0),
        (@p_azul, @e8,  'PIE2', 8.80, 0),
        (@p_azul, @e10, 'PIE2', 10.00, 0);
END

DECLARE @p_marron INT;
IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='COLOR' AND color='MARRON')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','COLOR','MARRON','Vidrio Color Marrón');
    SET @p_marron = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_marron, @e3,  'PIE2', 5.00, 0),
        (@p_marron, @e4,  'PIE2', 5.50, 0),
        (@p_marron, @e55, 'PIE2', 6.30, 0),
        (@p_marron, @e8,  'PIE2', 8.30, 0),
        (@p_marron, @e10, 'PIE2', 9.50, 0);
END

-- ===================== ESPEJO =====================
-- solido: hasta 5.5mm. azul y gris: desde 5.5mm (no hay 3mm ni 4mm).

DECLARE @p_esp_solido INT;
IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='ESPEJO' AND color='SOLIDO')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','ESPEJO','SOLIDO','Espejo Sólido');
    SET @p_esp_solido = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_esp_solido, @e3,  'PIE2', 6.50, 0),
        (@p_esp_solido, @e4,  'PIE2', 7.00, 0),
        (@p_esp_solido, @e55, 'PIE2', 7.80, 0);
END

DECLARE @p_esp_azul INT;
IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='ESPEJO' AND color='AZUL')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','ESPEJO','AZUL','Espejo Azul');
    SET @p_esp_azul = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_esp_azul, @e55, 'PIE2', 10.30, 0),
        (@p_esp_azul, @e8,  'PIE2', 12.30, 0),
        (@p_esp_azul, @e10, 'PIE2', 13.50, 0);
END

DECLARE @p_esp_gris INT;
IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='ESPEJO' AND color='GRIS')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','ESPEJO','GRIS','Espejo Gris');
    SET @p_esp_gris = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_esp_gris, @e55, 'PIE2', 13.30, 0),
        (@p_esp_gris, @e8,  'PIE2', 15.30, 0),
        (@p_esp_gris, @e10, 'PIE2', 16.50, 0);
END

-- ===================== FIGURA =====================
-- mismo precio que incoloro, solo hasta 5.5mm (no hay 8mm a mas)

DECLARE @p_catedral INT, @p_cruz INT, @p_flor INT;

IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='FIGURA' AND color='CATEDRAL')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','FIGURA','CATEDRAL','Vidrio Figura Catedral');
    SET @p_catedral = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_catedral, @e3,  'PIE2', 3.50, 0),
        (@p_catedral, @e4,  'PIE2', 4.00, 0),
        (@p_catedral, @e55, 'PIE2', 4.80, 0);
END

IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='FIGURA' AND color='CRUZ')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','FIGURA','CRUZ','Vidrio Figura Cruz');
    SET @p_cruz = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_cruz, @e3,  'PIE2', 3.50, 0),
        (@p_cruz, @e4,  'PIE2', 4.00, 0),
        (@p_cruz, @e55, 'PIE2', 4.80, 0);
END

IF NOT EXISTS (SELECT 1 FROM dbo.productos WHERE categoria='VIDRIO' AND tipo='FIGURA' AND color='FLOR')
BEGIN
    INSERT INTO dbo.productos (categoria, tipo, color, nombre) VALUES ('VIDRIO','FIGURA','FLOR','Vidrio Figura Flor');
    SET @p_flor = SCOPE_IDENTITY();
    INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo) VALUES
        (@p_flor, @e3,  'PIE2', 3.50, 0),
        (@p_flor, @e4,  'PIE2', 4.00, 0),
        (@p_flor, @e55, 'PIE2', 4.80, 0);
END

PRINT 'Catalogo de vidrios (color/espejo/figura) insertado.';
GO

-- ============================================================
-- Catalogo real de aluminio y accesorios
-- Aluminio: precio por cm lineal (CM_LINEAL).
-- Accesorios: por unidad (UNIDAD) o por cm (CM_LINEAL, felpa).
-- Idempotente: si el producto ya existe se actualiza su precio/nombre.
-- ============================================================

-- Caracteristica para materiales sin espesor ni medida (aluminio / accesorios)
DECLARE @c_sinmedida INT;
SELECT TOP 1 @c_sinmedida = id_caracteristica
FROM dbo.caracteristicas
WHERE espesor_cm IS NULL AND medida_cm IS NULL
ORDER BY id_caracteristica;
IF @c_sinmedida IS NULL
BEGIN
    INSERT INTO dbo.caracteristicas (espesor_cm, medida_cm) VALUES (NULL, NULL);
    SET @c_sinmedida = SCOPE_IDENTITY();
END

-- Quita el "Aluminio U13" de prueba (0.10) para dejar solo el del catalogo real.
-- Solo si no esta referenciado por un pedido o una compra (evita romper FKs).
IF NOT EXISTS (
    SELECT 1 FROM dbo.pedido_detalle pd
        INNER JOIN dbo.producto_variante pv ON pv.id_variante = pd.id_variante
        INNER JOIN dbo.productos p          ON p.id_producto = pv.id_producto
    WHERE p.categoria = 'ALUMINIO' AND p.tipo = 'U13'
    UNION ALL
    SELECT 1 FROM dbo.compra_detalle cd
        INNER JOIN dbo.producto_variante pv ON pv.id_variante = cd.id_variante
        INNER JOIN dbo.productos p          ON p.id_producto = pv.id_producto
    WHERE p.categoria = 'ALUMINIO' AND p.tipo = 'U13'
)
BEGIN
    DELETE m FROM dbo.movimientos_inventario m
        INNER JOIN dbo.producto_variante pv ON pv.id_variante = m.id_variante
        INNER JOIN dbo.productos p          ON p.id_producto = pv.id_producto
        WHERE p.categoria = 'ALUMINIO' AND p.tipo = 'U13';

    DELETE ip FROM dbo.inventario_piezas ip
        INNER JOIN dbo.producto_variante pv ON pv.id_variante = ip.id_variante
        INNER JOIN dbo.productos p          ON p.id_producto = pv.id_producto
        WHERE p.categoria = 'ALUMINIO' AND p.tipo = 'U13';

    DELETE pv FROM dbo.producto_variante pv
        INNER JOIN dbo.productos p ON p.id_producto = pv.id_producto
        WHERE p.categoria = 'ALUMINIO' AND p.tipo = 'U13';

    DELETE FROM dbo.productos WHERE categoria = 'ALUMINIO' AND tipo = 'U13';
END

-- (categoria, tipo, color, nombre, unidad de costo, precio)
DECLARE @catalogo TABLE (
    categoria NVARCHAR(20),
    tipo      NVARCHAR(50),
    color     NVARCHAR(30),
    nombre    NVARCHAR(150),
    unidad    NVARCHAR(10),
    precio    DECIMAL(10,2)
);

INSERT INTO @catalogo (categoria, tipo, color, nombre, unidad, precio) VALUES
    ('ALUMINIO',  'ANGULO GUIA',     'NEGRO',        'Aluminio Angulo Guia',     'CM_LINEAL', 0.15),
    ('ALUMINIO',  'ANGULO GUIA',     'ESTANDAR',     'Aluminio Angulo Guia',     'CM_LINEAL', 0.09),
    ('ALUMINIO',  'ANGULO GUIA',     'MADERA',       'Aluminio Angulo Guia',     'CM_LINEAL', 0.29),
    ('ALUMINIO',  'U13',             'NEGRO',        'Aluminio U13',             'CM_LINEAL', 0.06),
    ('ALUMINIO',  'U13',             'ESTANDAR',     'Aluminio U13',             'CM_LINEAL', 0.20),
    ('ALUMINIO',  'U13',             'MADERA',       'Aluminio U13',             'CM_LINEAL', 0.12),
    ('ALUMINIO',  'H8220',           'NEGRO',        'Aluminio H8220',           'CM_LINEAL', 0.25),
    ('ALUMINIO',  'H8220',           'ESTANDAR',     'Aluminio H8220',           'CM_LINEAL', 0.16),
    ('ALUMINIO',  'H8220',           'MADERA',       'Aluminio H8220',           'CM_LINEAL', 0.32),
    ('ALUMINIO',  'TUBO MULTIPLE',   'NEGRO',        'Aluminio Tubo Multiple',   'CM_LINEAL', 0.14),
    ('ALUMINIO',  'TUBO MULTIPLE',   'ESTANDAR',     'Aluminio Tubo Multiple',   'CM_LINEAL', 0.07),
    ('ALUMINIO',  'TUBO MULTIPLE',   'MADERA',       'Aluminio Tubo Multiple',   'CM_LINEAL', 0.22),
    ('ALUMINIO',  'PORTA FELPA',     'ESTANDAR',     'Aluminio Porta Felpa',     'CM_LINEAL', 0.014),
    ('ALUMINIO',  'PORTA FELPA',     'NEGRO',        'Aluminio Porta Felpa',     'CM_LINEAL', 0.021),
    ('ALUMINIO',  'PORTA FELPA',     'MADERA',       'Aluminio Porta Felpa',     'CM_LINEAL', 0.04),
    ('ALUMINIO',  'J PORTAFELPA',    'ESTANDAR',     'Aluminio J Portafelpa',    'CM_LINEAL', 0.03),
    ('ALUMINIO',  'J PORTAFELPA',    'NEGRO',        'Aluminio J Portafelpa',    'CM_LINEAL', 0.05),
    ('ALUMINIO',  'J PORTAFELPA',    'MADERA',       'Aluminio J Portafelpa',    'CM_LINEAL', 0.08),
    ('ALUMINIO',  'TUBO MULTIPLE SIMPLE', 'ESTANDAR','Aluminio Tubo Multiple Simple','CM_LINEAL', 0.04),
    ('ALUMINIO',  'TUBO MULTIPLE SIMPLE', 'NEGRO',   'Aluminio Tubo Multiple Simple','CM_LINEAL', 0.07),
    ('ALUMINIO',  'TUBO MULTIPLE SIMPLE', 'MADERA',  'Aluminio Tubo Multiple Simple','CM_LINEAL', 0.12),
    ('ACCESORIO', 'RUEDA 8220',      NULL,           'Accesorio Rueda 8220',     'UNIDAD',    2.00),
    ('ACCESORIO', 'FELPA 10',        'ESTANDAR',     'Accesorio Felpa 10',       'CM_LINEAL', 0.002),
    ('ACCESORIO', 'FELPA 10',        'NEGRO',        'Accesorio Felpa 10',       'CM_LINEAL', 0.005),
    ('ACCESORIO', 'FELPA 15',        'ESTANDAR',     'Accesorio Felpa 15',       'CM_LINEAL', 0.003),
    ('ACCESORIO', 'FELPA 15',        'NEGRO',        'Accesorio Felpa 15',       'CM_LINEAL', 0.006),
    ('ACCESORIO', 'FELPA 20',        'ESTANDAR',     'Accesorio Felpa 20',       'CM_LINEAL', 0.004),
    ('ACCESORIO', 'FELPA 20',        'NEGRO',        'Accesorio Felpa 20',       'CM_LINEAL', 0.007),
    ('ACCESORIO', 'SEGURO PISTILLO', 'NEGRO',        'Accesorio Seguro Pistillo','UNIDAD',    5.00),
    ('ACCESORIO', 'SEGURO PISTILLO', 'ESTANDAR',     'Accesorio Seguro Pistillo','UNIDAD',    3.00),
    ('ACCESORIO', 'SEGURO PISTILLO', 'MADERA',       'Accesorio Seguro Pistillo','UNIDAD',    6.00),
    ('ACCESORIO', 'SILICONA',        'NEGRA',        'Accesorio Silicona',       'UNIDAD',    12.00),
    ('ACCESORIO', 'SILICONA',        'TRANSPARENTE', 'Accesorio Silicona',       'UNIDAD',    10.00),
    ('ACCESORIO', 'SILICONA',        'BLANCA',       'Accesorio Silicona',       'UNIDAD',    11.00);

DECLARE @cat NVARCHAR(20), @tip NVARCHAR(50), @col NVARCHAR(30),
        @nom NVARCHAR(150), @uni NVARCHAR(10), @pre DECIMAL(10,2),
        @idProd INT, @idVar INT;

DECLARE cur_cat CURSOR LOCAL FAST_FORWARD FOR
    SELECT categoria, tipo, color, nombre, unidad, precio FROM @catalogo;
OPEN cur_cat;
FETCH NEXT FROM cur_cat INTO @cat, @tip, @col, @nom, @uni, @pre;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @idProd = NULL;
    SELECT TOP 1 @idProd = id_producto
    FROM dbo.productos
    WHERE categoria = @cat AND tipo = @tip AND ISNULL(color, '') = ISNULL(@col, '');

    IF @idProd IS NULL
    BEGIN
        INSERT INTO dbo.productos (categoria, tipo, color, nombre)
        VALUES (@cat, @tip, @col, @nom);
        SET @idProd = SCOPE_IDENTITY();
        INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo)
        VALUES (@idProd, @c_sinmedida, @uni, @pre, 0);
    END
    ELSE
    BEGIN
        UPDATE dbo.productos SET nombre = @nom, color = @col WHERE id_producto = @idProd;

        SET @idVar = NULL;
        SELECT TOP 1 @idVar = id_variante FROM dbo.producto_variante WHERE id_producto = @idProd;
        IF @idVar IS NULL
            INSERT INTO dbo.producto_variante (id_producto, id_caracteristica, unidad_costo, precio_unitario, stock_minimo)
            VALUES (@idProd, @c_sinmedida, @uni, @pre, 0);
        ELSE
            UPDATE dbo.producto_variante SET unidad_costo = @uni, precio_unitario = @pre
            WHERE id_variante = @idVar;
    END

    FETCH NEXT FROM cur_cat INTO @cat, @tip, @col, @nom, @uni, @pre;
END
CLOSE cur_cat;
DEALLOCATE cur_cat;

PRINT 'Catalogo de aluminio y accesorios insertado.';
GO

-- ============================================================
-- Modelos de ventana: catalogo base
-- Variables estandar disponibles (las pone el formulario):
--   ancho_abajo, ancho_arriba, ancho_centro,
--   alto_izq, alto_centro, alto_der,
--   tres_ancho (0/1), tres_alto (0/1),
--   max_ancho, max_alto, min_alto
-- ============================================================

INSERT INTO dbo.modelos_ventana (nombre, descripcion, orden)
SELECT v.nombre, v.descripcion, v.orden
FROM (VALUES
    (N'Ventana 2 fijas + 1 corrediza con alero',  N'2 hojas fijas y 1 corrediza, con alero', 1),
    (N'Ventana 2 fijas + 1 corrediza sin alero',  N'2 hojas fijas y 1 corrediza, sin alero', 2),
    (N'Ventana 1 fija + 1 corrediza con alero',   N'1 hoja fija y 1 corrediza, con alero', 3),
    (N'Ventana 1 fija + 1 corrediza sin alero',   N'1 hoja fija y 1 corrediza, sin alero', 4),
    (N'Ventana 2 fijas + 2 corredizas con alero', N'2 hojas fijas y 2 corredizas, con alero', 5)
) AS v(nombre, descripcion, orden)
WHERE NOT EXISTS (SELECT 1 FROM dbo.modelos_ventana m WHERE m.nombre = v.nombre);
GO

DECLARE @m1 INT = (SELECT id_modelo FROM dbo.modelos_ventana WHERE nombre = N'Ventana 2 fijas + 1 corrediza con alero');
DECLARE @m2 INT = (SELECT id_modelo FROM dbo.modelos_ventana WHERE nombre = N'Ventana 2 fijas + 1 corrediza sin alero');
DECLARE @m3 INT = (SELECT id_modelo FROM dbo.modelos_ventana WHERE nombre = N'Ventana 1 fija + 1 corrediza con alero');
DECLARE @m4 INT = (SELECT id_modelo FROM dbo.modelos_ventana WHERE nombre = N'Ventana 1 fija + 1 corrediza sin alero');
DECLARE @m5 INT = (SELECT id_modelo FROM dbo.modelos_ventana WHERE nombre = N'Ventana 2 fijas + 2 corredizas con alero');

-- ------------------------------------------------------------
-- Modelo 1: 2 fijas + 1 corrediza CON alero
-- ------------------------------------------------------------
IF @m1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.modelo_ventana_variable WHERE id_modelo = @m1)
BEGIN
    INSERT INTO dbo.modelo_ventana_variable (id_modelo, orden, nombre, formula) VALUES
    (@m1, 10, 'anclaje',        'max_alto - 3 - alero'),
    (@m1, 20, 'alto_fijo',      'max_alto - 3 - 1.5 - alero'),
    (@m1, 30, 'ancho_fijo_arr', 'IIF(tres_ancho=1, ancho_centro, ancho_abajo)/3'),
    (@m1, 40, 'ancho_fijo_aba', 'ancho_abajo/3'),
    (@m1, 50, 'max_fijo',       'IIF(ancho_fijo_arr>ancho_fijo_aba, ancho_fijo_arr, ancho_fijo_aba)'),
    (@m1, 60, 'corredizo_ancho','ancho_abajo - 2*max_fijo'),
    (@m1, 70, 'corredizo_alto', 'anclaje - 2.5'),
    (@m1, 80, 'largo_tubo',     'IIF(tres_ancho=1, IIF(ancho_arriba>ancho_centro, ancho_arriba, ancho_centro), ancho_abajo)'),
    (@m1, 90, 'u13_alero',      'IIF(tres_ancho=1, ancho_arriba, ancho_abajo)'),
    (@m1, 100,'dos_vidrios',    'IIF(ancho_abajo>120 OR ancho_arriba>120, 1, 0)'),
    (@m1, 110,'ancho_vid_aler', 'IIF(dos_vidrios=1, ancho_arriba/2, ancho_arriba)'),
    (@m1, 120,'alto_aler_1',    'IIF(tres_alto=1, IIF(alto_izq>alto_centro, alto_izq, alto_centro), alto_izq) - 1 - anclaje'),
    (@m1, 130,'alto_aler_2',    'IIF(tres_alto=1, IIF(alto_centro>alto_der, alto_centro, alto_der), alto_izq) - 1 - anclaje'),
    (@m1, 140,'alto_aler',      'IIF(tres_alto=1, max_alto, alto_izq) - 1 - anclaje');

    INSERT INTO dbo.modelo_ventana_componente (id_modelo, orden, categoria, tipo, rol_color, tipo_medida, expr_largo, expr_cantidad, expr_ancho, expr_alto, condicion) VALUES
    (@m1, 10, 'ALUMINIO','ANGULO GUIA','MATERIAL','LARGO','ancho_abajo',NULL,NULL,NULL,NULL),
    (@m1, 20, 'ALUMINIO','TUBO MULTIPLE','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m1, 30, 'ACCESORIO','FELPA 10','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m1, 40, 'ACCESORIO','FELPA 20','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m1, 50, 'ALUMINIO','U13','MATERIAL','LARGO','u13_alero',NULL,NULL,NULL,NULL),
    (@m1, 60, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo_arr','alto_fijo',NULL),
    (@m1, 70, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo_aba','alto_fijo',NULL),
    (@m1, 80, 'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo_arr',NULL,NULL,NULL,NULL),
    (@m1, 90, 'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m1, 100,'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo_aba',NULL,NULL,NULL,NULL),
    (@m1, 110,'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m1, 120,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'corredizo_ancho','corredizo_alto',NULL),
    (@m1, 130,'ALUMINIO','H8220','MATERIAL','LARGO','corredizo_ancho+1',NULL,NULL,NULL,NULL),
    (@m1, 140,'ACCESORIO','RUEDA 8220','NINGUNO','CANTIDAD',NULL,'2',NULL,NULL,NULL),
    (@m1, 150,'ACCESORIO','SEGURO PISTILLO','VENTANA','CANTIDAD',NULL,'1',NULL,NULL,NULL),
    (@m1, 160,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m1, 170,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m1, 180,'ACCESORIO','FELPA 15','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m1, 190,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m1, 200,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m1, 210,'ACCESORIO','FELPA 20','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m1, 220,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler_1','dos_vidrios=1'),
    (@m1, 230,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler_2','dos_vidrios=1'),
    (@m1, 240,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m1, 250,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m1, 260,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m1, 270,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler','dos_vidrios=0'),
    (@m1, 280,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=0'),
    (@m1, 290,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=0'),
    (@m1, 300,'ACCESORIO','SILICONA','SILICONA','CANTIDAD',NULL,'2',NULL,NULL,NULL);

    INSERT INTO dbo.modelo_ventana_validacion (id_modelo, condicion, mensaje) VALUES
    (@m1, 'max_alto < 90', 'Este modelo lleva alero: para alturas menores a 90 cm use un modelo sin alero.'),
    (@m1, 'tres_alto=1 AND (max_alto-min_alto)>5', 'Con 3 alturas distintas, la diferencia maxima permitida es 5 cm.');
END

-- ------------------------------------------------------------
-- Modelo 2: 2 fijas + 1 corrediza SIN alero
-- ------------------------------------------------------------
IF @m2 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.modelo_ventana_variable WHERE id_modelo = @m2)
BEGIN
    INSERT INTO dbo.modelo_ventana_variable (id_modelo, orden, nombre, formula) VALUES
    (@m2, 10, 'anclaje',        'max_alto'),
    (@m2, 20, 'alto_fijo',      'max_alto - 0.5'),
    (@m2, 30, 'ancho_fijo_arr', 'IIF(tres_ancho=1, ancho_centro, ancho_abajo)/3'),
    (@m2, 40, 'ancho_fijo_aba', 'ancho_abajo/3'),
    (@m2, 50, 'max_fijo',       'IIF(ancho_fijo_arr>ancho_fijo_aba, ancho_fijo_arr, ancho_fijo_aba)'),
    (@m2, 60, 'corredizo_ancho','ancho_abajo - 2*max_fijo'),
    (@m2, 70, 'corredizo_alto', 'anclaje - 1.5'),
    (@m2, 80, 'largo_tubo',     'IIF(tres_ancho=1, IIF(ancho_arriba>ancho_centro, ancho_arriba, ancho_centro), ancho_abajo)');

    INSERT INTO dbo.modelo_ventana_componente (id_modelo, orden, categoria, tipo, rol_color, tipo_medida, expr_largo, expr_cantidad, expr_ancho, expr_alto, condicion) VALUES
    (@m2, 10, 'ALUMINIO','ANGULO GUIA','MATERIAL','LARGO','ancho_abajo',NULL,NULL,NULL,NULL),
    (@m2, 20, 'ALUMINIO','TUBO MULTIPLE SIMPLE','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m2, 30, 'ACCESORIO','FELPA 10','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m2, 40, 'ACCESORIO','FELPA 20','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m2, 50, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo_arr','alto_fijo',NULL),
    (@m2, 60, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo_aba','alto_fijo',NULL),
    (@m2, 70, 'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo_arr',NULL,NULL,NULL,NULL),
    (@m2, 80, 'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m2, 90, 'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo_aba',NULL,NULL,NULL,NULL),
    (@m2, 100,'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m2, 110,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'corredizo_ancho','corredizo_alto',NULL),
    (@m2, 120,'ALUMINIO','H8220','MATERIAL','LARGO','corredizo_ancho+1',NULL,NULL,NULL,NULL),
    (@m2, 130,'ACCESORIO','RUEDA 8220','NINGUNO','CANTIDAD',NULL,'2',NULL,NULL,NULL),
    (@m2, 140,'ACCESORIO','SEGURO PISTILLO','VENTANA','CANTIDAD',NULL,'1',NULL,NULL,NULL),
    (@m2, 150,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m2, 160,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m2, 170,'ACCESORIO','FELPA 15','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m2, 180,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m2, 190,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m2, 200,'ACCESORIO','FELPA 20','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL);

    INSERT INTO dbo.modelo_ventana_validacion (id_modelo, condicion, mensaje) VALUES
    (@m2, 'max_alto >= 90', 'Para 90 cm o mas de alto se debe usar un modelo con alero.'),
    (@m2, 'tres_alto=1 AND (max_alto-min_alto)>5', 'Con 3 alturas distintas, la diferencia maxima permitida es 5 cm.');
END

-- ------------------------------------------------------------
-- Modelo 3: 1 fija + 1 corrediza CON alero
-- ------------------------------------------------------------
IF @m3 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.modelo_ventana_variable WHERE id_modelo = @m3)
BEGIN
    INSERT INTO dbo.modelo_ventana_variable (id_modelo, orden, nombre, formula) VALUES
    (@m3, 10, 'anclaje',        'max_alto - 3 - alero'),
    (@m3, 20, 'alto_fijo',      'max_alto - 3 - 1.5 - alero'),
    (@m3, 30, 'ancho_fijo',     'ancho_abajo/2'),
    (@m3, 40, 'corredizo_ancho','ancho_abajo/2'),
    (@m3, 50, 'corredizo_alto', 'anclaje - 2.5'),
    (@m3, 60, 'largo_tubo',     'IIF(tres_ancho=1, IIF(ancho_arriba>ancho_centro, ancho_arriba, ancho_centro), ancho_abajo)'),
    (@m3, 70, 'u13_alero',      'IIF(tres_ancho=1, ancho_arriba, ancho_abajo)'),
    (@m3, 80, 'dos_vidrios',    'IIF(ancho_abajo>120 OR ancho_arriba>120, 1, 0)'),
    (@m3, 90, 'ancho_vid_aler', 'IIF(dos_vidrios=1, ancho_arriba/2, ancho_arriba)'),
    (@m3, 100,'alto_aler_1',    'IIF(tres_alto=1, IIF(alto_izq>alto_centro, alto_izq, alto_centro), alto_izq) - 1 - anclaje'),
    (@m3, 110,'alto_aler_2',    'IIF(tres_alto=1, IIF(alto_centro>alto_der, alto_centro, alto_der), alto_izq) - 1 - anclaje'),
    (@m3, 120,'alto_aler',      'IIF(tres_alto=1, max_alto, alto_izq) - 1 - anclaje');

    INSERT INTO dbo.modelo_ventana_componente (id_modelo, orden, categoria, tipo, rol_color, tipo_medida, expr_largo, expr_cantidad, expr_ancho, expr_alto, condicion) VALUES
    (@m3, 10, 'ALUMINIO','ANGULO GUIA','MATERIAL','LARGO','ancho_abajo',NULL,NULL,NULL,NULL),
    (@m3, 20, 'ALUMINIO','TUBO MULTIPLE','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m3, 30, 'ACCESORIO','FELPA 10','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m3, 40, 'ACCESORIO','FELPA 20','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m3, 50, 'ALUMINIO','U13','MATERIAL','LARGO','u13_alero',NULL,NULL,NULL,NULL),
    (@m3, 60, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo','alto_fijo',NULL),
    (@m3, 70, 'ALUMINIO','J PORTAFELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m3, 80, 'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo',NULL,NULL,NULL,NULL),
    (@m3, 90, 'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m3, 100,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'corredizo_ancho','corredizo_alto',NULL),
    (@m3, 110,'ALUMINIO','H8220','MATERIAL','LARGO','corredizo_ancho+1',NULL,NULL,NULL,NULL),
    (@m3, 120,'ACCESORIO','RUEDA 8220','NINGUNO','CANTIDAD',NULL,'2',NULL,NULL,NULL),
    (@m3, 130,'ACCESORIO','SEGURO PISTILLO','VENTANA','CANTIDAD',NULL,'1',NULL,NULL,NULL),
    (@m3, 140,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m3, 150,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m3, 160,'ACCESORIO','FELPA 15','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m3, 170,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m3, 180,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m3, 190,'ACCESORIO','FELPA 20','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m3, 200,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler_1','dos_vidrios=1'),
    (@m3, 210,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler_2','dos_vidrios=1'),
    (@m3, 220,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m3, 230,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m3, 240,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m3, 250,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler','dos_vidrios=0'),
    (@m3, 260,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=0'),
    (@m3, 270,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=0'),
    (@m3, 280,'ACCESORIO','SILICONA','SILICONA','CANTIDAD',NULL,'2',NULL,NULL,NULL);

    INSERT INTO dbo.modelo_ventana_validacion (id_modelo, condicion, mensaje) VALUES
    (@m3, 'max_alto < 90', 'Este modelo lleva alero: para alturas menores a 90 cm use un modelo sin alero.'),
    (@m3, 'tres_alto=1 AND (max_alto-min_alto)>5', 'Con 3 alturas distintas, la diferencia maxima permitida es 5 cm.');
END

-- ------------------------------------------------------------
-- Modelo 4: 1 fija + 1 corrediza SIN alero
-- ------------------------------------------------------------
IF @m4 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.modelo_ventana_variable WHERE id_modelo = @m4)
BEGIN
    INSERT INTO dbo.modelo_ventana_variable (id_modelo, orden, nombre, formula) VALUES
    (@m4, 10, 'anclaje',        'max_alto'),
    (@m4, 20, 'alto_fijo',      'max_alto - 0.5'),
    (@m4, 30, 'ancho_fijo',     'ancho_abajo/2'),
    (@m4, 40, 'corredizo_ancho','ancho_abajo/2'),
    (@m4, 50, 'corredizo_alto', 'anclaje - 1.5'),
    (@m4, 60, 'largo_tubo',     'IIF(tres_ancho=1, IIF(ancho_arriba>ancho_centro, ancho_arriba, ancho_centro), ancho_abajo)');

    INSERT INTO dbo.modelo_ventana_componente (id_modelo, orden, categoria, tipo, rol_color, tipo_medida, expr_largo, expr_cantidad, expr_ancho, expr_alto, condicion) VALUES
    (@m4, 10, 'ALUMINIO','ANGULO GUIA','MATERIAL','LARGO','ancho_abajo',NULL,NULL,NULL,NULL),
    (@m4, 20, 'ALUMINIO','TUBO MULTIPLE SIMPLE','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m4, 30, 'ACCESORIO','FELPA 10','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m4, 40, 'ACCESORIO','FELPA 20','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m4, 50, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo','alto_fijo',NULL),
    (@m4, 60, 'ALUMINIO','J PORTAFELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m4, 70, 'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo',NULL,NULL,NULL,NULL),
    (@m4, 80, 'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m4, 90, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'corredizo_ancho','corredizo_alto',NULL),
    (@m4, 100,'ALUMINIO','H8220','MATERIAL','LARGO','corredizo_ancho+1',NULL,NULL,NULL,NULL),
    (@m4, 110,'ACCESORIO','RUEDA 8220','NINGUNO','CANTIDAD',NULL,'2',NULL,NULL,NULL),
    (@m4, 120,'ACCESORIO','SEGURO PISTILLO','VENTANA','CANTIDAD',NULL,'1',NULL,NULL,NULL),
    (@m4, 130,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m4, 140,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m4, 150,'ACCESORIO','FELPA 15','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m4, 160,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m4, 170,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m4, 180,'ACCESORIO','FELPA 20','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL);

    INSERT INTO dbo.modelo_ventana_validacion (id_modelo, condicion, mensaje) VALUES
    (@m4, 'max_alto >= 90', 'Para 90 cm o mas de alto se debe usar un modelo con alero.'),
    (@m4, 'tres_alto=1 AND (max_alto-min_alto)>5', 'Con 3 alturas distintas, la diferencia maxima permitida es 5 cm.');
END

-- ------------------------------------------------------------
-- Modelo 5: 2 fijas + 2 corredizas CON alero
-- ------------------------------------------------------------
IF @m5 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.modelo_ventana_variable WHERE id_modelo = @m5)
BEGIN
    INSERT INTO dbo.modelo_ventana_variable (id_modelo, orden, nombre, formula) VALUES
    (@m5, 10, 'anclaje',        'max_alto - 3 - alero'),
    (@m5, 20, 'alto_fijo',      'max_alto - 3 - 1.5 - alero'),
    (@m5, 30, 'ancho_fijo',     'ancho_abajo/4'),
    (@m5, 40, 'corredizo_ancho','(ancho_abajo - 2*ancho_fijo)/2'),
    (@m5, 50, 'corredizo_alto', 'anclaje - 2.5'),
    (@m5, 60, 'largo_tubo',     'IIF(tres_ancho=1, IIF(ancho_arriba>ancho_centro, ancho_arriba, ancho_centro), ancho_abajo)'),
    (@m5, 70, 'u13_alero',      'IIF(tres_ancho=1, ancho_arriba, ancho_abajo)'),
    (@m5, 80, 'dos_vidrios',    'IIF(ancho_abajo>120 OR ancho_arriba>120, 1, 0)'),
    (@m5, 90, 'ancho_vid_aler', 'IIF(dos_vidrios=1, ancho_arriba/2, ancho_arriba)'),
    (@m5, 100,'alto_aler_1',    'IIF(tres_alto=1, IIF(alto_izq>alto_centro, alto_izq, alto_centro), alto_izq) - 1 - anclaje'),
    (@m5, 110,'alto_aler_2',    'IIF(tres_alto=1, IIF(alto_centro>alto_der, alto_centro, alto_der), alto_izq) - 1 - anclaje'),
    (@m5, 120,'alto_aler',      'IIF(tres_alto=1, max_alto, alto_izq) - 1 - anclaje');

    INSERT INTO dbo.modelo_ventana_componente (id_modelo, orden, categoria, tipo, rol_color, tipo_medida, expr_largo, expr_cantidad, expr_ancho, expr_alto, condicion) VALUES
    (@m5, 10, 'ALUMINIO','ANGULO GUIA','MATERIAL','LARGO','ancho_abajo',NULL,NULL,NULL,NULL),
    (@m5, 20, 'ALUMINIO','TUBO MULTIPLE','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m5, 30, 'ACCESORIO','FELPA 10','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m5, 40, 'ACCESORIO','FELPA 20','MATERIAL','LARGO','largo_tubo',NULL,NULL,NULL,NULL),
    (@m5, 50, 'ALUMINIO','U13','MATERIAL','LARGO','u13_alero',NULL,NULL,NULL,NULL),
    (@m5, 60, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo','alto_fijo',NULL),
    (@m5, 70, 'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_fijo','alto_fijo',NULL),
    (@m5, 80, 'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo',NULL,NULL,NULL,NULL),
    (@m5, 90, 'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 100,'ALUMINIO','U13','MATERIAL','LARGO','ancho_fijo',NULL,NULL,NULL,NULL),
    (@m5, 110,'ALUMINIO','U13','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 120,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'corredizo_ancho','corredizo_alto',NULL),
    (@m5, 130,'ALUMINIO','H8220','MATERIAL','LARGO','corredizo_ancho+1',NULL,NULL,NULL,NULL),
    (@m5, 140,'ACCESORIO','RUEDA 8220','NINGUNO','CANTIDAD',NULL,'2',NULL,NULL,NULL),
    (@m5, 150,'ACCESORIO','SEGURO PISTILLO','VENTANA','CANTIDAD',NULL,'1',NULL,NULL,NULL),
    (@m5, 160,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 170,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 180,'ACCESORIO','FELPA 15','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 190,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m5, 200,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m5, 210,'ACCESORIO','FELPA 20','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m5, 220,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'corredizo_ancho','corredizo_alto',NULL),
    (@m5, 230,'ALUMINIO','H8220','MATERIAL','LARGO','corredizo_ancho+1',NULL,NULL,NULL,NULL),
    (@m5, 240,'ACCESORIO','RUEDA 8220','NINGUNO','CANTIDAD',NULL,'2',NULL,NULL,NULL),
    (@m5, 250,'ACCESORIO','SEGURO PISTILLO','VENTANA','CANTIDAD',NULL,'1',NULL,NULL,NULL),
    (@m5, 260,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 270,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 280,'ACCESORIO','FELPA 15','MATERIAL','LARGO','anclaje',NULL,NULL,NULL,NULL),
    (@m5, 290,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m5, 300,'ALUMINIO','PORTA FELPA','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m5, 310,'ACCESORIO','FELPA 20','MATERIAL','LARGO','anclaje-1',NULL,NULL,NULL,NULL),
    (@m5, 320,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler_1','dos_vidrios=1'),
    (@m5, 330,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler_2','dos_vidrios=1'),
    (@m5, 340,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m5, 350,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m5, 360,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=1'),
    (@m5, 370,'VIDRIO',NULL,'MATERIAL','VIDRIO',NULL,NULL,'ancho_vid_aler','alto_aler','dos_vidrios=0'),
    (@m5, 380,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=0'),
    (@m5, 390,'ALUMINIO','U13','MATERIAL','LARGO','max_alto-2-anclaje',NULL,NULL,NULL,'dos_vidrios=0'),
    (@m5, 400,'ACCESORIO','SILICONA','SILICONA','CANTIDAD',NULL,'2',NULL,NULL,NULL);

    INSERT INTO dbo.modelo_ventana_validacion (id_modelo, condicion, mensaje) VALUES
    (@m5, 'max_alto < 90', 'Este modelo lleva alero: para alturas menores a 90 cm use un modelo sin alero.'),
    (@m5, 'tres_alto=1 AND (max_alto-min_alto)>5', 'Con 3 alturas distintas, la diferencia maxima permitida es 5 cm.');
END
GO

-- ------------------------------------------------------------
-- Bases ya creadas: el alero estaba fijo en 35 dentro de las formulas de los
-- modelos con alero. Ahora es un dato que envia el formulario, asi que se
-- reemplaza 35 por la variable "alero". En una base nueva los modelos ya se
-- insertan con la variable "alero" (este UPDATE no hace nada).
-- ------------------------------------------------------------
UPDATE dbo.modelo_ventana_variable
SET formula = REPLACE(formula, '35', 'alero')
WHERE nombre IN ('anclaje', 'alto_fijo') AND formula LIKE '%35%';
GO

-- ------------------------------------------------------------
-- Migracion: 3 decimales para costo de compra y medidas de pieza
-- (el usuario puede registrar felpa a 0.009 soles o medidas 100.125 cm)
-- Idempotente: solo altera si la precision actual es menor.
-- ------------------------------------------------------------
IF EXISTS (SELECT 1 FROM sys.columns c
           INNER JOIN sys.tables t ON t.object_id = c.object_id
           WHERE t.name = 'producto_variante' AND c.name = 'precio_unitario'
             AND c.scale < 3)
    ALTER TABLE dbo.producto_variante ALTER COLUMN precio_unitario DECIMAL(10,3) NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns c
           INNER JOIN sys.tables t ON t.object_id = c.object_id
           WHERE t.name = 'compras' AND c.name = 'total'
             AND c.scale < 3)
    ALTER TABLE dbo.compras ALTER COLUMN total DECIMAL(12,3) NOT NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns c
           INNER JOIN sys.tables t ON t.object_id = c.object_id
           WHERE t.name = 'compra_detalle' AND c.name IN ('cantidad','costo_unitario','subtotal')
             AND c.scale < 3)
BEGIN
    ALTER TABLE dbo.compra_detalle ALTER COLUMN cantidad DECIMAL(12,3) NOT NULL;
    ALTER TABLE dbo.compra_detalle ALTER COLUMN costo_unitario DECIMAL(12,3) NOT NULL;
    ALTER TABLE dbo.compra_detalle ALTER COLUMN subtotal DECIMAL(12,3) NOT NULL;
END
GO
IF COL_LENGTH('dbo.compra_detalle', 'piezas') IS NULL
    ALTER TABLE dbo.compra_detalle ADD piezas INT NOT NULL
        CONSTRAINT df_cdet_piezas DEFAULT 1;
GO
IF COL_LENGTH('dbo.compra_detalle', 'ancho_cm') IS NULL
    ALTER TABLE dbo.compra_detalle ADD ancho_cm DECIMAL(9,3) NULL;
GO
IF COL_LENGTH('dbo.compra_detalle', 'alto_cm') IS NULL
    ALTER TABLE dbo.compra_detalle ADD alto_cm DECIMAL(9,3) NULL;
GO
IF COL_LENGTH('dbo.compra_detalle', 'largo_cm') IS NULL
    ALTER TABLE dbo.compra_detalle ADD largo_cm DECIMAL(9,3) NULL;
GO
IF EXISTS (SELECT 1 FROM sys.columns c
           INNER JOIN sys.tables t ON t.object_id = c.object_id
           WHERE t.name = 'inventario_piezas' AND c.name IN ('ancho_cm','alto_cm','largo_cm')
             AND c.scale < 3)
BEGIN
    -- idx_piezas_medidas depende de ancho_cm: se quita y se vuelve a crear
    IF EXISTS (SELECT 1 FROM sys.indexes
               WHERE name = 'idx_piezas_medidas' AND object_id = OBJECT_ID(N'dbo.inventario_piezas'))
        DROP INDEX idx_piezas_medidas ON dbo.inventario_piezas;

    ALTER TABLE dbo.inventario_piezas ALTER COLUMN ancho_cm DECIMAL(9,3) NULL;
    ALTER TABLE dbo.inventario_piezas ALTER COLUMN alto_cm DECIMAL(9,3) NULL;
    ALTER TABLE dbo.inventario_piezas ALTER COLUMN largo_cm DECIMAL(9,3) NULL;

    CREATE INDEX idx_piezas_medidas ON dbo.inventario_piezas(ancho_cm, alto_cm);
END
GO

PRINT 'Base de datos vidrieria lista (esquema + datos + migraciones).';
GO

-- ============================================================
-- [REPARACION] 1) Enlace compra -> pedido para datos EXISTENTES.
--    Idempotente: solo toca lineas COMPRA_NUEVA sin pieza y piezas
--    DISPONIBLES de origen COMPRA. Empareja variante + medidas
--    normalizando NULL como 0 (pedido guarda 0.00, inventario NULL).
-- ============================================================
DECLARE @Enlazadas TABLE (id_pieza INT PRIMARY KEY, id_item INT);
;WITH pendientes AS (
    SELECT pd.id_detalle, pd.id_item, pd.id_variante, pd.ancho_cm, pd.alto_cm, pd.largo_cm,
           ROW_NUMBER() OVER (PARTITION BY pd.id_variante, ISNULL(pd.ancho_cm,0),
                              ISNULL(pd.alto_cm,0), ISNULL(pd.largo_cm,0)
                              ORDER BY pd.id_detalle) AS rn
    FROM dbo.pedido_detalle pd
    WHERE pd.estado='ACTIVO' AND pd.accion='COMPRA_NUEVA' AND pd.id_pieza IS NULL
      AND EXISTS (SELECT 1 FROM dbo.pedido_item pi
                  WHERE pi.id_item=pd.id_item AND pi.estado<>'CANCELADO')
), nuevas AS (
    SELECT ip.id_pieza, ip.id_variante, ip.ancho_cm, ip.alto_cm, ip.largo_cm, ip.id_compra_detalle,
           ROW_NUMBER() OVER (PARTITION BY ip.id_variante, ISNULL(ip.ancho_cm,0),
                              ISNULL(ip.alto_cm,0), ISNULL(ip.largo_cm,0)
                              ORDER BY ip.id_pieza) AS rn
    FROM dbo.inventario_piezas ip
    WHERE ip.origen='COMPRA' AND ip.estado='DISPONIBLE'
)
UPDATE pd SET pd.id_pieza=n.id_pieza, pd.accion='USA_EXISTENTE', pd.id_compra_detalle=n.id_compra_detalle
OUTPUT inserted.id_pieza, inserted.id_item INTO @Enlazadas
FROM dbo.pedido_detalle pd
INNER JOIN pendientes p ON p.id_detalle=pd.id_detalle
INNER JOIN nuevas n ON n.id_variante=p.id_variante AND n.rn=p.rn
AND ISNULL(n.ancho_cm,0)=ISNULL(p.ancho_cm,0)
AND ISNULL(n.alto_cm,0)=ISNULL(p.alto_cm,0)
AND ISNULL(n.largo_cm,0)=ISNULL(p.largo_cm,0);

UPDATE ip SET ip.estado='VENDIDA'
FROM dbo.inventario_piezas ip
INNER JOIN @Enlazadas e ON e.id_pieza=ip.id_pieza;

INSERT INTO dbo.movimientos_inventario (id_variante, id_pieza, tipo, motivo, cantidad, id_usuario, id_pedido, observacion)
SELECT ip.id_variante, e.id_pieza, 'SALIDA', 'VENTA', 1, NULL, pi.id_pedido,
       'Enlace automatico compra-pedido (reparacion)'
FROM @Enlazadas e
INNER JOIN dbo.inventario_piezas ip ON ip.id_pieza=e.id_pieza
INNER JOIN dbo.pedido_item pi ON pi.id_item=e.id_item;

IF EXISTS (SELECT 1 FROM @Enlazadas)
BEGIN
    DECLARE @pEd INT;
    DECLARE curPed CURSOR LOCAL FAST_FORWARD FOR
        SELECT DISTINCT pi.id_pedido FROM @Enlazadas e
        INNER JOIN dbo.pedido_item pi ON pi.id_item=e.id_item;
    OPEN curPed; FETCH NEXT FROM curPed INTO @pEd;
    WHILE @@FETCH_STATUS = 0 BEGIN
        EXEC dbo.sp_ped_recalcular_estados @id_pedido=@pEd;
        FETCH NEXT FROM curPed INTO @pEd;
    END
    CLOSE curPed; DEALLOCATE curPed;
END
GO

-- ============================================================
-- [REPARACION] 2) Fechas de ingreso insertadas con anio fuera de rango
--    (reloj desfasado al momento del INSERT). Usa la fecha de la compra
--    ligada; si no tiene, la fecha actual.
-- ============================================================
UPDATE ip SET fecha_ingreso = ISNULL(CONVERT(DATETIME2, c.fecha), dbo.fn_hora_peru())
FROM dbo.inventario_piezas ip
INNER JOIN dbo.compra_detalle cd ON cd.id_compra_detalle = ip.id_compra_detalle
INNER JOIN dbo.compras c ON c.id_compra = cd.id_compra
WHERE ip.fecha_ingreso > DATEADD(YEAR, 2, ISNULL(c.fecha, dbo.fn_hora_peru()))
   OR ip.fecha_ingreso < DATEADD(YEAR, -5, ISNULL(c.fecha, dbo.fn_hora_peru()));

UPDATE ip SET fecha_ingreso = dbo.fn_hora_peru()
FROM dbo.inventario_piezas ip
LEFT JOIN dbo.compra_detalle cd ON cd.id_compra_detalle = ip.id_compra_detalle
WHERE cd.id_compra_detalle IS NULL
  AND (ip.fecha_ingreso > DATEADD(YEAR, 2, dbo.fn_hora_peru())
    OR ip.fecha_ingreso < DATEADD(YEAR, -5, dbo.fn_hora_peru()));

UPDATE m SET fecha = ISNULL(CONVERT(DATETIME2, c.fecha), dbo.fn_hora_peru())
FROM dbo.movimientos_inventario m
INNER JOIN dbo.compra_detalle cd ON cd.id_compra_detalle = m.id_compra_detalle
INNER JOIN dbo.compras c ON c.id_compra = cd.id_compra
WHERE m.fecha > DATEADD(YEAR, 2, ISNULL(c.fecha, dbo.fn_hora_peru()))
   OR m.fecha < DATEADD(YEAR, -5, ISNULL(c.fecha, dbo.fn_hora_peru()));
GO

PRINT 'OK';

GO
-- INICIO MODULO PROVEEDORES
-- Proveedores: ejecutar en la misma BD de la aplicación, antes de usar el módulo.
-- No borra compras ni cambia sus nombres históricos. Reejecutable.
SET XACT_ABORT ON;
GO
IF OBJECT_ID(N'dbo.proveedores',N'U') IS NULL
CREATE TABLE dbo.proveedores (
    id_proveedor INT IDENTITY(1,1) PRIMARY KEY,
    nombre NVARCHAR(150) NOT NULL,
    documento NVARCHAR(20) NULL,
    telefono NVARCHAR(20) NULL,
    direccion NVARCHAR(255) NULL,
    version_proveedor ROWVERSION NOT NULL,
    tipo_persona NVARCHAR(10) NULL,
    tipo_documento NVARCHAR(15) NULL
);
GO
IF COL_LENGTH('dbo.compras','id_proveedor') IS NULL
    ALTER TABLE dbo.compras ADD id_proveedor INT NULL;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    -- Se agrupan únicamente nombres idénticos (tras quitar espacios externos).
    -- Variantes ortográficas quedan separadas para no fusionar proveedores distintos.
    INSERT INTO dbo.proveedores(nombre)
    SELECT DISTINCT COALESCE(NULLIF(LTRIM(RTRIM(c.proveedor)),N''),N'Proveedor histórico sin nombre') COLLATE Latin1_General_100_BIN2
    FROM dbo.compras c
    WHERE c.id_proveedor IS NULL AND NOT EXISTS (
        SELECT 1 FROM dbo.proveedores p WITH (UPDLOCK,HOLDLOCK)
        WHERE p.nombre COLLATE Latin1_General_100_BIN2 =
            COALESCE(NULLIF(LTRIM(RTRIM(c.proveedor)),N''),N'Proveedor histórico sin nombre') COLLATE Latin1_General_100_BIN2);
    UPDATE c SET id_proveedor = p.id_proveedor
    FROM dbo.compras c
    CROSS APPLY (SELECT MIN(id_proveedor) AS id_proveedor FROM dbo.proveedores p
        WHERE p.nombre COLLATE Latin1_General_100_BIN2 =
            COALESCE(NULLIF(LTRIM(RTRIM(c.proveedor)),N''),N'Proveedor histórico sin nombre') COLLATE Latin1_General_100_BIN2) p
    WHERE c.id_proveedor IS NULL;
    IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name=N'fk_compra_proveedor' AND parent_object_id=OBJECT_ID(N'dbo.compras'))
        ALTER TABLE dbo.compras WITH CHECK ADD CONSTRAINT fk_compra_proveedor
            FOREIGN KEY(id_proveedor) REFERENCES dbo.proveedores(id_proveedor);
    IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name=N'IX_compras_proveedor' AND object_id=OBJECT_ID(N'dbo.compras'))
        CREATE INDEX IX_compras_proveedor ON dbo.compras(id_proveedor);
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
-- INICIO ACTUALIZACION PROVEEDORES
IF COL_LENGTH('dbo.proveedores','version_proveedor') IS NULL
    ALTER TABLE dbo.proveedores ADD version_proveedor ROWVERSION NOT NULL;
IF COL_LENGTH('dbo.proveedores','tipo_persona') IS NULL
    ALTER TABLE dbo.proveedores ADD tipo_persona NVARCHAR(10) NULL;
IF COL_LENGTH('dbo.proveedores','tipo_documento') IS NULL
    ALTER TABLE dbo.proveedores ADD tipo_documento NVARCHAR(15) NULL;
GO

-- Los registros anteriores quedan sin clasificar y mantienen sus datos.
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.proveedores') AND name = 'CK_proveedores_identificacion')
    ALTER TABLE dbo.proveedores WITH CHECK ADD CONSTRAINT CK_proveedores_identificacion CHECK (
        (tipo_persona IS NULL AND tipo_documento IS NULL)
        OR (tipo_persona IS NOT NULL AND tipo_documento IS NOT NULL AND (
            (tipo_persona = N'NATURAL' AND tipo_documento IN (N'DNI',N'RUC',N'SIN DOCUMENTO'))
            OR (tipo_persona = N'JURIDICA' AND tipo_documento = N'RUC'))));
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE parent_object_id = OBJECT_ID('dbo.proveedores') AND name = 'CK_proveedores_documento')
    ALTER TABLE dbo.proveedores WITH CHECK ADD CONSTRAINT CK_proveedores_documento CHECK (
        tipo_documento IS NULL
        OR (tipo_documento = N'SIN DOCUMENTO' AND documento IS NULL)
        OR (tipo_documento IN (N'DNI',N'RUC') AND documento IS NOT NULL
            AND documento COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^0-9]%'
            AND DATALENGTH(documento) = CASE WHEN tipo_documento = N'DNI' THEN 16 ELSE 22 END
            AND (tipo_documento <> N'RUC'
                OR (tipo_persona = N'JURIDICA' AND LEFT(documento,2) = N'20')
                OR (tipo_persona = N'NATURAL' AND LEFT(documento,2) IN (N'10',N'15')))));
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('dbo.proveedores') AND name = 'UX_proveedores_documento')
    CREATE UNIQUE INDEX UX_proveedores_documento ON dbo.proveedores(tipo_documento,documento)
    WHERE tipo_documento IS NOT NULL AND documento IS NOT NULL;
GO
IF OBJECT_ID(N'dbo.sp_prov_listar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_prov_listar;
GO


CREATE PROCEDURE dbo.sp_prov_listar
    @texto NVARCHAR(150) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @texto = NULLIF(LTRIM(RTRIM(@texto)), N'');
    DECLARE @patron NVARCHAR(604);
    SET @patron = N'%' + REPLACE(REPLACE(REPLACE(REPLACE(
        @texto, N'\', N'\\'), N'%', N'\%'), N'_', N'\_'), N'[', N'\[') + N'%';
    SELECT id_proveedor, nombre, documento, telefono, direccion, version_proveedor,
           CASE tipo_persona WHEN N'NATURAL' THEN N'Natural' WHEN N'JURIDICA' THEN N'Jurídica' ELSE N'Por clasificar' END AS tipo_persona,
           COALESCE(tipo_documento,N'Por clasificar') AS tipo_documento
    FROM dbo.proveedores
    WHERE @texto IS NULL
       OR nombre LIKE @patron ESCAPE N'\'
       OR documento LIKE @patron ESCAPE N'\'
       OR telefono LIKE @patron ESCAPE N'\'
    ORDER BY nombre, id_proveedor;
END;
GO
IF OBJECT_ID(N'dbo.sp_prov_obtener', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_prov_obtener;
GO


CREATE PROCEDURE dbo.sp_prov_obtener
    @id_proveedor INT
AS
BEGIN
    SET NOCOUNT ON;
    IF @id_proveedor IS NULL OR @id_proveedor <= 0
        THROW 50101, 'Seleccione un proveedor valido.', 1;
    SELECT id_proveedor, nombre, documento, telefono, direccion, version_proveedor,
           tipo_persona, tipo_documento
    FROM dbo.proveedores WHERE id_proveedor = @id_proveedor;
END;
GO
IF OBJECT_ID(N'dbo.sp_prov_guardar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_prov_guardar;
GO


CREATE PROCEDURE dbo.sp_prov_guardar
    @id_proveedor INT = 0,
    @nombre NVARCHAR(MAX),
    @documento NVARCHAR(MAX) = NULL,
    @telefono NVARCHAR(MAX) = NULL,
    @direccion NVARCHAR(MAX) = NULL,
    @version_original VARBINARY(8) = NULL,
    @tipo_persona NVARCHAR(MAX) = NULL,
    @tipo_documento NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @nombre = NULLIF(LTRIM(RTRIM(@nombre)), N'');
    SET @documento = NULLIF(LTRIM(RTRIM(@documento)), N'');
    SET @telefono = NULLIF(LTRIM(RTRIM(@telefono)), N'');
    SET @direccion = NULLIF(LTRIM(RTRIM(@direccion)), N'');
    SET @tipo_persona = UPPER(NULLIF(LTRIM(RTRIM(@tipo_persona)), N''));
    SET @tipo_documento = UPPER(NULLIF(LTRIM(RTRIM(@tipo_documento)), N''));
    IF @id_proveedor IS NULL OR @id_proveedor < 0
        THROW 50101, 'El ID del proveedor no es valido.', 1;
    IF @nombre IS NULL
        THROW 50102, 'Ingrese el nombre del proveedor.', 1;
    IF DATALENGTH(@nombre) > 300
        THROW 50103, 'El nombre admite hasta 150 caracteres.', 1;
    IF DATALENGTH(@documento) > 40
        THROW 50104, 'El documento admite hasta 20 caracteres.', 1;
    IF DATALENGTH(@telefono) > 40
        THROW 50105, 'El telefono admite hasta 20 caracteres.', 1;
    IF DATALENGTH(@direccion) > 510
        THROW 50106, 'La direccion admite hasta 255 caracteres.', 1;
    IF @telefono IS NOT NULL AND (
        @telefono COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9+() -]%'
        OR CHARINDEX(N'+', SUBSTRING(@telefono,2,20)) > 0
        OR LEN(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(@telefono,N' ',N''),N'+',N''),N'(',N''),N')',N''),N'-',N'')) NOT BETWEEN 7 AND 15)
        THROW 50110, 'El telefono debe contener entre 7 y 15 digitos. El + solo se permite al inicio.', 1;
    IF @telefono IS NOT NULL AND (
        LEN(@telefono)-LEN(REPLACE(@telefono,N'(',N'')) <> LEN(@telefono)-LEN(REPLACE(@telefono,N')',N''))
        OR LEN(@telefono)-LEN(REPLACE(@telefono,N'(',N'')) > 1
        OR (CHARINDEX(N'(',@telefono) > 0 AND CHARINDEX(N'(',@telefono) > CHARINDEX(N')',@telefono)))
        THROW 50110, 'Revise los parentesis del telefono; se permite un par alrededor del codigo de area.', 1;
    IF @id_proveedor > 0 AND (@version_original IS NULL OR DATALENGTH(@version_original) <> 8)
        THROW 50109, 'Recargue el proveedor antes de guardar sus cambios.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;
        IF @id_proveedor > 0
        BEGIN
            DECLARE @version_actual BINARY(8);
            SELECT @version_actual = version_proveedor
            FROM dbo.proveedores WITH (UPDLOCK, HOLDLOCK)
            WHERE id_proveedor = @id_proveedor;
            IF @version_actual IS NULL
                THROW 50107, 'El proveedor ya no existe. Actualice el listado.', 1;
            IF @version_actual <> @version_original
                THROW 50109, 'Otro trabajador modifico este proveedor. Presione Recargar y revise los datos antes de guardar.', 1;
            IF @tipo_persona IS NULL AND @tipo_documento IS NULL
                SELECT @tipo_persona = tipo_persona, @tipo_documento = tipo_documento
                FROM dbo.proveedores WHERE id_proveedor = @id_proveedor;
        END;

        IF NOT ((@tipo_persona IS NULL AND @tipo_documento IS NULL)
            OR (@tipo_persona IS NOT NULL AND @tipo_documento IS NOT NULL AND (
                (@tipo_persona = N'NATURAL' AND @tipo_documento IN (N'DNI',N'RUC',N'SIN DOCUMENTO'))
                OR (@tipo_persona = N'JURIDICA' AND @tipo_documento = N'RUC'))))
            THROW 50113, 'Seleccione un tipo de persona y documento compatibles. La persona juridica requiere RUC.', 1;
        IF @tipo_documento = N'SIN DOCUMENTO' AND @documento IS NOT NULL
            THROW 50114, 'Deje el numero vacio si selecciona Sin documento.', 1;
        IF @tipo_documento IN (N'DNI',N'RUC') AND (
            @documento IS NULL OR @documento COLLATE Latin1_General_100_BIN2 LIKE N'%[^0-9]%'
            OR DATALENGTH(@documento) <> CASE WHEN @tipo_documento = N'DNI' THEN 16 ELSE 22 END)
            THROW 50114, 'Ingrese 8 digitos para DNI u 11 digitos para RUC, sin espacios ni letras.', 1;
        IF @tipo_documento = N'RUC' AND (
            (@tipo_persona = N'JURIDICA' AND LEFT(@documento,2) <> N'20')
            OR (@tipo_persona = N'NATURAL' AND LEFT(@documento,2) NOT IN (N'10',N'15')))
            THROW 50114, 'El RUC debe empezar por 20 para persona juridica, o por 10 o 15 para natural.', 1;

        IF @documento IS NOT NULL AND EXISTS (
            SELECT 1 FROM dbo.proveedores WITH (UPDLOCK,HOLDLOCK)
            WHERE LTRIM(RTRIM(documento)) = @documento AND id_proveedor <> @id_proveedor
              AND (@tipo_documento IS NULL OR tipo_documento IS NULL OR tipo_documento = @tipo_documento))
            THROW 50115, 'El documento ya pertenece a otro proveedor. Busque el registro existente.', 1;

        IF @id_proveedor = 0
        BEGIN
            INSERT INTO dbo.proveedores (nombre, documento, telefono, direccion, tipo_persona, tipo_documento)
            VALUES (@nombre, @documento, @telefono, @direccion, @tipo_persona, @tipo_documento);
            SET @id_proveedor = CONVERT(INT, SCOPE_IDENTITY());
        END
        ELSE
            UPDATE dbo.proveedores
            SET nombre = @nombre, documento = @documento,
                telefono = @telefono, direccion = @direccion,
                tipo_persona = @tipo_persona, tipo_documento = @tipo_documento
            WHERE id_proveedor = @id_proveedor;
        COMMIT TRANSACTION;
        SELECT @id_proveedor AS id_proveedor;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601,2627)
            THROW 50115, 'El documento ya pertenece a otro proveedor. Busque el registro existente.', 1;
        THROW;
    END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.sp_prov_tiene_compras', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_prov_tiene_compras;
GO


CREATE PROCEDURE dbo.sp_prov_tiene_compras
    @id_proveedor INT
AS
BEGIN
    SET NOCOUNT ON;
    IF @id_proveedor IS NULL OR @id_proveedor <= 0
        THROW 50101, 'Seleccione un proveedor valido.', 1;
    SELECT CONVERT(BIT, CASE WHEN EXISTS (
        SELECT 1 FROM dbo.compras WHERE id_proveedor = @id_proveedor)
        THEN 1 ELSE 0 END) AS tiene_compras;
END;
GO
IF OBJECT_ID(N'dbo.sp_prov_eliminar', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_prov_eliminar;
GO


CREATE PROCEDURE dbo.sp_prov_eliminar
    @id_proveedor INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @id_proveedor IS NULL OR @id_proveedor <= 0
        THROW 50101, 'Seleccione un proveedor valido.', 1;
    BEGIN TRY
        BEGIN TRANSACTION;
        IF NOT EXISTS (
            SELECT 1 FROM dbo.proveedores WITH (XLOCK, HOLDLOCK)
            WHERE id_proveedor = @id_proveedor)
            THROW 50107, 'El proveedor ya no existe. Actualice el listado.', 1;
        IF EXISTS (
            SELECT 1 FROM dbo.compras WITH (UPDLOCK, HOLDLOCK)
            WHERE id_proveedor = @id_proveedor)
            THROW 50108, 'El proveedor tiene compras y no se puede eliminar. Su historial debe conservarse.', 1;
        DELETE FROM dbo.proveedores WHERE id_proveedor = @id_proveedor;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF OBJECT_ID(N'dbo.sp_prov_documento_coincidente', N'P') IS NOT NULL DROP PROCEDURE dbo.sp_prov_documento_coincidente;
GO


CREATE PROCEDURE dbo.sp_prov_documento_coincidente
    @documento NVARCHAR(20),
    @id_excluir INT = 0,
    @tipo_documento NVARCHAR(15) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @documento = NULLIF(LTRIM(RTRIM(@documento)), N'');
    SET @tipo_documento = UPPER(NULLIF(LTRIM(RTRIM(@tipo_documento)), N''));
    IF @id_excluir IS NULL OR @id_excluir < 0
        THROW 50101, 'El ID del proveedor no es valido.', 1;
    SELECT id_proveedor, nombre
    FROM dbo.proveedores
    WHERE @documento IS NOT NULL AND LTRIM(RTRIM(documento)) = @documento
      AND id_proveedor <> @id_excluir
      AND (@tipo_documento IS NULL OR tipo_documento IS NULL OR tipo_documento = @tipo_documento)
    ORDER BY nombre, id_proveedor;
END;
GO

-- FIN MODULO PROVEEDORES

-- ============================================================
-- CATALOGO SIMULADO DE PROVEEDORES (antes 02_proveedores_simulados.sql)
-- Nombres comerciales FICTICIOS. No representa empresas verificadas ni
-- incluye RUC/DNI/telefonos inventados. Solo reemplaza los nombres
-- provisionales indicados, conservando sus IDs. El nombre historico
-- almacenado en cada compra no se modifica. Reejecutable.
-- ============================================================
SET XACT_ABORT ON;
GO
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @catalogo TABLE(anterior NVARCHAR(150), nombre NVARCHAR(150), direccion NVARCHAR(255));
    INSERT INTO @catalogo VALUES
        (N'doce', N'Vidrios y Cristales Horizonte', N'Lima, zona industrial. Almacen de vidrios y espejos.'),
        (N'los', N'Distribuidora de Aluminios Costa Central', N'Lima, zona comercial. Almacen de perfiles de aluminio.'),
        (N'trece', N'Suministros para Vidrieria Las Palmeras', N'Lima, zona comercial. Distribucion de accesorios y fijaciones.');
    DECLARE @anterior NVARCHAR(150), @nombre NVARCHAR(150), @direccion NVARCHAR(255), @id INT, @version BINARY(8);
    DECLARE catalogo CURSOR LOCAL FAST_FORWARD FOR SELECT anterior,nombre,direccion FROM @catalogo;
    OPEN catalogo;
    FETCH NEXT FROM catalogo INTO @anterior,@nombre,@direccion;
    WHILE @@FETCH_STATUS=0
    BEGIN
        -- Si ya se aplico el catalogo, no se vuelve a insertar ni se sobrescriben cambios posteriores.
        IF NOT EXISTS(SELECT 1 FROM dbo.proveedores WITH (UPDLOCK,HOLDLOCK) WHERE nombre=@nombre)
        BEGIN
            SET @id=NULL;
            SET @version=NULL;
            SELECT @id=id_proveedor,@version=version_proveedor
            FROM dbo.proveedores WITH (UPDLOCK,HOLDLOCK)
            WHERE nombre COLLATE Latin1_General_100_BIN2=@anterior COLLATE Latin1_General_100_BIN2
              AND documento IS NULL;
            IF @id IS NULL
                EXEC dbo.sp_prov_guardar @nombre=@nombre,@direccion=@direccion,
                    @tipo_persona=N'NATURAL',@tipo_documento=N'SIN DOCUMENTO';
            ELSE
                EXEC dbo.sp_prov_guardar @id_proveedor=@id,@nombre=@nombre,@direccion=@direccion,
                    @version_original=@version,@tipo_persona=N'NATURAL',@tipo_documento=N'SIN DOCUMENTO';
        END;
        FETCH NEXT FROM catalogo INTO @anterior,@nombre,@direccion;
    END;
    CLOSE catalogo;
    DEALLOCATE catalogo;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

PRINT 'Script unico ejecutado: esquema, modulos, catalogos y proveedores listos.';
GO
