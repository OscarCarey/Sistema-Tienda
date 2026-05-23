-- ============================================================
--  SISTEMA DE GESTIÓN DE CLIENTES - TIENDA
--  Base de datos: tienda_clientes
-- ============================================================

CREATE DATABASE IF NOT EXISTS tienda_clientes;
USE tienda_clientes;

-- ============================================================
--  TABLAS
-- ============================================================

CREATE TABLE categorias_cliente (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    nombre      VARCHAR(50)  NOT NULL,
    descripcion VARCHAR(200) NOT NULL,
    min_facturas INT         NOT NULL,
    min_monto   DECIMAL(10,2) NOT NULL
);

CREATE TABLE clientes (
    id           INT AUTO_INCREMENT PRIMARY KEY,
    cedula       VARCHAR(20)   NOT NULL UNIQUE,
    nombre       VARCHAR(100)  NOT NULL,
    telefono     VARCHAR(20),
    correo       VARCHAR(100),
    direccion    VARCHAR(200),
    id_categoria INT NOT NULL DEFAULT 1,
    FOREIGN KEY (id_categoria) REFERENCES categorias_cliente(id)
);

CREATE TABLE productos (
    id     INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100)   NOT NULL,
    precio DECIMAL(10, 2) NOT NULL
);

CREATE TABLE facturas (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    id_cliente  INT            NOT NULL,
    fecha       DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    total       DECIMAL(10, 2) NOT NULL DEFAULT 0,
    FOREIGN KEY (id_cliente) REFERENCES clientes(id)
);

CREATE TABLE detalle_factura (
    id               INT AUTO_INCREMENT PRIMARY KEY,
    id_factura       INT            NOT NULL,
    id_producto      INT            NOT NULL,
    cantidad         INT            NOT NULL,
    precio_unitario  DECIMAL(10, 2) NOT NULL,
    FOREIGN KEY (id_factura)  REFERENCES facturas(id),
    FOREIGN KEY (id_producto) REFERENCES productos(id)
);

-- ============================================================
--  DATOS PREDEFINIDOS - POLÍTICAS DE LA TIENDA
-- ============================================================

INSERT INTO categorias_cliente (nombre, descripcion, min_facturas, min_monto) VALUES
('Casual',       'Cliente nuevo o con compras esporádicas',                    0, 0),
('Regular',      'Cliente frecuente con gasto moderado',                       5, 0),
('Preferencial', 'Cliente con alto gasto aunque compre con menor frecuencia',  0, 300000),
('VIP',          'Cliente frecuente y con alto volumen de gasto',              5, 300000);

-- ============================================================
--  PROCEDIMIENTOS ALMACENADOS
-- ============================================================

DELIMITER $$

-- ------------------------------------------------------------
--  CATEGORÍAS
-- ------------------------------------------------------------

CREATE PROCEDURE sp_listar_categorias()
BEGIN
    SELECT id, nombre, descripcion, min_facturas, min_monto
    FROM categorias_cliente
    ORDER BY min_monto, min_facturas;
END$$

-- ------------------------------------------------------------
--  CLIENTES
-- ------------------------------------------------------------

CREATE PROCEDURE sp_listar_clientes()
BEGIN
    SELECT
        c.id,
        c.cedula,
        c.nombre,
        c.telefono,
        c.correo,
        c.direccion,
        cat.nombre AS categoria,
        COUNT(f.id)               AS total_facturas,
        COALESCE(SUM(f.total), 0) AS gasto_total
    FROM clientes c
    JOIN categorias_cliente cat ON cat.id = c.id_categoria
    LEFT JOIN facturas f ON f.id_cliente = c.id
    GROUP BY c.id, c.cedula, c.nombre, c.telefono, c.correo, c.direccion, cat.nombre
    ORDER BY c.id;
END$$

CREATE PROCEDURE sp_insertar_cliente(
    IN p_cedula    VARCHAR(20),
    IN p_nombre    VARCHAR(100),
    IN p_telefono  VARCHAR(20),
    IN p_correo    VARCHAR(100),
    IN p_direccion VARCHAR(200)
)
BEGIN
    INSERT INTO clientes (cedula, nombre, telefono, correo, direccion, id_categoria)
    VALUES (p_cedula, p_nombre, p_telefono, p_correo, p_direccion, 1);
END$$

CREATE PROCEDURE sp_eliminar_cliente(IN p_id INT)
BEGIN
    DELETE FROM clientes WHERE id = p_id;
END$$

-- ------------------------------------------------------------
--  ACTUALIZAR CATEGORÍA  (se llama internamente)
-- ------------------------------------------------------------

CREATE PROCEDURE sp_actualizar_categoria_cliente(IN p_id_cliente INT)
BEGIN
    DECLARE v_facturas INT;
    DECLARE v_gasto    DECIMAL(10,2);
    DECLARE v_id_cat   INT;

    -- Calcular métricas del cliente
    SELECT COUNT(id), COALESCE(SUM(total), 0)
    INTO v_facturas, v_gasto
    FROM facturas
    WHERE id_cliente = p_id_cliente;

    -- Aplicar reglas de negocio
    IF v_facturas >= 5 AND v_gasto >= 300000 THEN
        SET v_id_cat = 4; -- VIP
    ELSEIF v_gasto >= 300000 AND v_facturas < 5 THEN
        SET v_id_cat = 3; -- Preferencial
    ELSEIF v_facturas >= 5 AND v_gasto < 300000 THEN
        SET v_id_cat = 2; -- Regular
    ELSE
        SET v_id_cat = 1; -- Casual
    END IF;

    UPDATE clientes SET id_categoria = v_id_cat WHERE id = p_id_cliente;
END$$

-- ------------------------------------------------------------
--  PRODUCTOS
-- ------------------------------------------------------------

CREATE PROCEDURE sp_listar_productos()
BEGIN
    SELECT id, nombre, precio FROM productos ORDER BY nombre;
END$$

CREATE PROCEDURE sp_insertar_producto(
    IN p_nombre  VARCHAR(100),
    IN p_precio  DECIMAL(10,2)
)
BEGIN
    INSERT INTO productos (nombre, precio) VALUES (p_nombre, p_precio);
END$$

CREATE PROCEDURE sp_eliminar_producto(IN p_id INT)
BEGIN
    DELETE FROM productos WHERE id = p_id;
END$$

-- ------------------------------------------------------------
--  FACTURAS
-- ------------------------------------------------------------

CREATE PROCEDURE sp_listar_facturas()
BEGIN
    SELECT
        f.id,
        c.nombre AS cliente,
        f.fecha,
        f.total,
        cat.nombre AS categoria_cliente
    FROM facturas f
    JOIN clientes c          ON c.id = f.id_cliente
    JOIN categorias_cliente cat ON cat.id = c.id_categoria
    ORDER BY f.fecha DESC;
END$$

CREATE PROCEDURE sp_insertar_factura(IN p_id_cliente INT)
BEGIN
    INSERT INTO facturas (id_cliente, fecha, total)
    VALUES (p_id_cliente, NOW(), 0);

    SELECT LAST_INSERT_ID() AS id_factura;
END$$

CREATE PROCEDURE sp_eliminar_factura(IN p_id INT)
BEGIN
    DECLARE v_cliente INT;

    SELECT id_cliente INTO v_cliente FROM facturas WHERE id = p_id;

    DELETE FROM detalle_factura WHERE id_factura = p_id;
    DELETE FROM facturas         WHERE id = p_id;

    -- Recalcular categoría tras eliminar la factura
    CALL sp_actualizar_categoria_cliente(v_cliente);
END$$

-- ------------------------------------------------------------
--  DETALLE DE FACTURA
-- ------------------------------------------------------------

CREATE PROCEDURE sp_listar_detalle_factura(IN p_id_factura INT)
BEGIN
    SELECT
        df.id,
        p.nombre AS producto,
        df.cantidad,
        df.precio_unitario,
        (df.cantidad * df.precio_unitario) AS subtotal
    FROM detalle_factura df
    JOIN productos p ON p.id = df.id_producto
    WHERE df.id_factura = p_id_factura;
END$$

CREATE PROCEDURE sp_agregar_detalle_factura(
    IN p_id_factura  INT,
    IN p_id_producto INT,
    IN p_cantidad    INT
)
BEGIN
    DECLARE v_precio     DECIMAL(10,2);
    DECLARE v_id_cliente INT;

    SELECT precio INTO v_precio FROM productos WHERE id = p_id_producto;

    INSERT INTO detalle_factura (id_factura, id_producto, cantidad, precio_unitario)
    VALUES (p_id_factura, p_id_producto, p_cantidad, v_precio);

    -- Recalcular total de la factura
    UPDATE facturas
    SET total = (
        SELECT SUM(cantidad * precio_unitario)
        FROM detalle_factura
        WHERE id_factura = p_id_factura
    )
    WHERE id = p_id_factura;

    -- Obtener cliente y actualizar su categoría
    SELECT id_cliente INTO v_id_cliente FROM facturas WHERE id = p_id_factura;
    CALL sp_actualizar_categoria_cliente(v_id_cliente);
END$$

CREATE PROCEDURE sp_eliminar_detalle_factura(
    IN p_id_detalle INT,
    IN p_id_factura INT
)
BEGIN
    DECLARE v_id_cliente INT;

    DELETE FROM detalle_factura WHERE id = p_id_detalle;

    -- Recalcular total
    UPDATE facturas
    SET total = COALESCE((
        SELECT SUM(cantidad * precio_unitario)
        FROM detalle_factura
        WHERE id_factura = p_id_factura
    ), 0)
    WHERE id = p_id_factura;

    SELECT id_cliente INTO v_id_cliente FROM facturas WHERE id = p_id_factura;
    CALL sp_actualizar_categoria_cliente(v_id_cliente);
END$$

DELIMITER ;
