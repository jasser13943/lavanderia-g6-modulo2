-- =====================================================================
-- Proyecto 6: Sistema de gestión de una lavandería industrial (Grupo 6)
-- MÓDULO 2: Recolección, Boleta Digital y Firma  (CU05, CU06, CU07, CU08)
-- Responsable: Melany Nayely Murillo Aguirre
--
-- Tablas del módulo: boletas_recoleccion, detalle_recoleccion, ordenes_trabajo
-- Tablas de otros módulos que este módulo necesita (se crean solo si no
-- existen, con la misma estructura del diccionario de datos):
--   tipos_prenda, contratos (Módulo 1), vehiculos, conductores, rutas,
--   paradas_ruta (Módulo 4), bitacora (Seguridad)
--
-- ORDEN DE IMPORTACIÓN EN phpMyAdmin:
--   1. database/lavanderia_bd.sql      (roles, clientes, usuarios)
--   2. database/modulo2_recoleccion.sql (este archivo)
-- =====================================================================

USE lavanderia_bd;

-- ---------------------------------------------------------------------
-- Tablas de apoyo (dueños: otros módulos)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS bitacora (
    bitacora_id     INT          NOT NULL AUTO_INCREMENT,
    usuario_id      INT          NULL,
    accion          VARCHAR(100) NOT NULL,
    tabla_afectada  VARCHAR(50)  NULL,
    fecha_hora      DATETIME     NOT NULL,
    PRIMARY KEY (bitacora_id),
    CONSTRAINT fk_bitacora_usuarios FOREIGN KEY (usuario_id) REFERENCES usuarios (usuario_id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS tipos_prenda (
    tipo_prenda_id    INT           NOT NULL AUTO_INCREMENT,
    nombre            VARCHAR(50)   NOT NULL,
    peso_promedio_kg  DECIMAL(6,3)  NOT NULL,
    tratamiento       VARCHAR(100)  NULL,
    activo            BOOLEAN       NOT NULL DEFAULT 1,
    PRIMARY KEY (tipo_prenda_id),
    UNIQUE KEY uq_tipos_prenda_nombre (nombre)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS contratos (
    contrato_id             INT            NOT NULL AUTO_INCREMENT,
    cliente_id              INT            NOT NULL,
    tipo_tarifa             VARCHAR(15)    NOT NULL,   -- Por kilogramo o por pieza
    tarifa_base             DECIMAL(10,2)  NOT NULL,
    frecuencia_recoleccion  VARCHAR(30)    NULL,
    horario_recoleccion     VARCHAR(30)    NULL,
    dias_credito            INT            NOT NULL DEFAULT 0,
    fecha_inicio            DATE           NOT NULL,
    fecha_fin               DATE           NULL,
    estado                  VARCHAR(15)    NOT NULL DEFAULT 'Activo', -- Activo, vencido o cancelado
    PRIMARY KEY (contrato_id),
    CONSTRAINT fk_contratos_clientes FOREIGN KEY (cliente_id) REFERENCES clientes (cliente_id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS vehiculos (
    vehiculo_id   INT           NOT NULL AUTO_INCREMENT,
    placa         VARCHAR(15)   NOT NULL,
    tipo          VARCHAR(30)   NULL,
    capacidad_kg  DECIMAL(8,2)  NULL,
    activo        BOOLEAN       NOT NULL DEFAULT 1,
    PRIMARY KEY (vehiculo_id),
    UNIQUE KEY uq_vehiculos_placa (placa)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS conductores (
    conductor_id  INT          NOT NULL AUTO_INCREMENT,
    usuario_id    INT          NOT NULL,
    licencia      VARCHAR(20)  NULL,
    telefono      VARCHAR(20)  NULL,
    PRIMARY KEY (conductor_id),
    UNIQUE KEY uq_conductores_usuario (usuario_id),
    CONSTRAINT fk_conductores_usuarios FOREIGN KEY (usuario_id) REFERENCES usuarios (usuario_id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS rutas (
    ruta_id       INT          NOT NULL AUTO_INCREMENT,
    fecha         DATE         NOT NULL,
    zona          VARCHAR(50)  NULL,
    vehiculo_id   INT          NOT NULL,
    conductor_id  INT          NOT NULL,
    estado        VARCHAR(15)  NOT NULL DEFAULT 'Planificada', -- Planificada, en curso o finalizada
    PRIMARY KEY (ruta_id),
    CONSTRAINT fk_rutas_vehiculos   FOREIGN KEY (vehiculo_id)  REFERENCES vehiculos (vehiculo_id),
    CONSTRAINT fk_rutas_conductores FOREIGN KEY (conductor_id) REFERENCES conductores (conductor_id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS paradas_ruta (
    parada_id      INT          NOT NULL AUTO_INCREMENT,
    ruta_id        INT          NOT NULL,
    cliente_id     INT          NOT NULL,
    orden_visita   INT          NOT NULL,
    tipo_parada    VARCHAR(15)  NOT NULL,  -- Recolección o entrega
    hora_estimada  TIME         NULL,
    hora_real      TIME         NULL,
    estado         VARCHAR(15)  NOT NULL DEFAULT 'Pendiente',
    PRIMARY KEY (parada_id),
    CONSTRAINT fk_paradas_rutas    FOREIGN KEY (ruta_id)    REFERENCES rutas (ruta_id),
    CONSTRAINT fk_paradas_clientes FOREIGN KEY (cliente_id) REFERENCES clientes (cliente_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Tablas del MÓDULO 2
-- ---------------------------------------------------------------------

-- Boleta digital de recolección (CU05, CU06, CU07)
-- Notas sobre el diccionario de datos:
--   * estado se amplía a VARCHAR(20) porque 'Pendiente de firma' tiene 18 caracteres.
--   * fecha_firma, nombre_firmante y firma_hash salen de CU07 (fecha y hora de la firma),
--     P06 (nombre de quien firma) y el Formato de impresión 1 (hash verificador).
CREATE TABLE IF NOT EXISTS boletas_recoleccion (
    boleta_rec_id    INT            NOT NULL AUTO_INCREMENT,
    cliente_id       INT            NOT NULL,
    parada_id        INT            NULL,
    conductor_id     INT            NOT NULL,
    fecha_hora       DATETIME       NOT NULL,
    peso_total_kg    DECIMAL(8,2)   NOT NULL DEFAULT 0,
    total_piezas     INT            NOT NULL DEFAULT 0,
    observaciones    VARCHAR(255)   NULL,
    firma_cliente    MEDIUMBLOB     NULL,
    fecha_firma      DATETIME       NULL,
    nombre_firmante  VARCHAR(100)   NULL,
    firma_hash       CHAR(64)       NULL,
    estado           VARCHAR(20)    NOT NULL DEFAULT 'Pendiente de firma', -- Pendiente de firma, Firmada o Anulada
    PRIMARY KEY (boleta_rec_id),
    KEY idx_boletas_rec_estado (estado),
    CONSTRAINT fk_boletas_rec_clientes    FOREIGN KEY (cliente_id)   REFERENCES clientes (cliente_id),
    CONSTRAINT fk_boletas_rec_paradas     FOREIGN KEY (parada_id)    REFERENCES paradas_ruta (parada_id),
    CONSTRAINT fk_boletas_rec_conductores FOREIGN KEY (conductor_id) REFERENCES conductores (conductor_id)
) ENGINE=InnoDB;

-- Detalle de la boleta: una fila por tipo de prenda
CREATE TABLE IF NOT EXISTS detalle_recoleccion (
    detalle_rec_id  INT           NOT NULL AUTO_INCREMENT,
    boleta_rec_id   INT           NOT NULL,
    tipo_prenda_id  INT           NOT NULL,
    cantidad        INT           NOT NULL,
    peso_kg         DECIMAL(8,2)  NOT NULL,
    PRIMARY KEY (detalle_rec_id),
    UNIQUE KEY uq_detalle_rec_boleta_prenda (boleta_rec_id, tipo_prenda_id),
    CONSTRAINT fk_detalle_rec_boletas FOREIGN KEY (boleta_rec_id)  REFERENCES boletas_recoleccion (boleta_rec_id),
    CONSTRAINT fk_detalle_rec_prendas FOREIGN KEY (tipo_prenda_id) REFERENCES tipos_prenda (tipo_prenda_id)
) ENGINE=InnoDB;

-- Orden de trabajo: se crea SOLO cuando el cliente firma la boleta (regla 4.15.1)
CREATE TABLE IF NOT EXISTS ordenes_trabajo (
    orden_id           INT          NOT NULL AUTO_INCREMENT,
    boleta_rec_id      INT          NOT NULL,
    fecha_creacion     DATETIME     NOT NULL,
    fecha_compromiso   DATE         NULL,
    prioridad          VARCHAR(10)  NOT NULL DEFAULT 'Normal',   -- Normal o urgente
    estado             VARCHAR(20)  NOT NULL DEFAULT 'Pendiente', -- Pendiente, en proceso, terminada o entregada
    PRIMARY KEY (orden_id),
    UNIQUE KEY uq_ordenes_boleta (boleta_rec_id),
    CONSTRAINT fk_ordenes_boletas FOREIGN KEY (boleta_rec_id) REFERENCES boletas_recoleccion (boleta_rec_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Datos de prueba (no se duplican si se vuelve a importar)
-- Contraseñas:  conductor1 / Conductor123   supervisor1 / Supervisor123   hotel_demo / Hotel123
-- ---------------------------------------------------------------------
INSERT IGNORE INTO tipos_prenda (nombre, peso_promedio_kg, tratamiento) VALUES
('Sábana',   0.750, 'Lavado a 60 °C con blanqueador'),
('Toalla',   0.400, 'Lavado a 60 °C, suavizante'),
('Mantel',   0.500, 'Desmanchado intensivo'),
('Uniforme', 0.350, 'Lavado delicado a 40 °C');

INSERT INTO contratos (cliente_id, tipo_tarifa, tarifa_base, frecuencia_recoleccion, horario_recoleccion, dias_credito, fecha_inicio, estado)
SELECT 1, 'Por kilogramo', 18.00, 'Diaria', '08:00 - 10:00', 15, '2026-01-01', 'Activo'
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM contratos WHERE cliente_id = 1);

INSERT IGNORE INTO usuarios (rol_id, cliente_id, nombre_usuario, nombre_completo, correo, contrasena_hash, fecha_creacion) VALUES
(2, NULL, 'conductor1',  'Juan Pérez',            'conductor1@lavanderia.hn',  '$2y$10$7XBKjGB0caT51QkRMbWZ1.uvGGsNmGJsTtZLoRpPebM6cz4TTf3Py', NOW()),
(4, NULL, 'supervisor1', 'Supervisor Lavandería', 'supervisor1@lavanderia.hn', '$2y$10$JM9qbjy3o4AO9mq3kmQOTu4R4OhACiUtMNqxGcJHmPmLnScc.0Kw6', NOW()),
(6, 1,    'hotel_demo',  'Carlos Mendoza',        'contacto@hoteldemo.com',    '$2y$10$z5qJK06oxO08Dmafa82X1eupvjC.vyK3z.e5jTe7yDDAzlITevZBS', NOW());

INSERT INTO conductores (usuario_id, licencia, telefono)
SELECT u.usuario_id, 'LIC-0104', '9327-2347' FROM usuarios u
WHERE u.nombre_usuario = 'conductor1'
  AND NOT EXISTS (SELECT 1 FROM conductores c WHERE c.usuario_id = u.usuario_id);

INSERT IGNORE INTO vehiculos (placa, tipo, capacidad_kg) VALUES ('HCM-4521', 'Camión', 1500.00);

-- Ruta de HOY para conductor1 con una parada de recolección en Hotel Demo
INSERT INTO rutas (fecha, zona, vehiculo_id, conductor_id, estado)
SELECT CURDATE(), 'Centro', v.vehiculo_id, c.conductor_id, 'Planificada'
FROM vehiculos v, conductores c JOIN usuarios u ON u.usuario_id = c.usuario_id
WHERE v.placa = 'HCM-4521' AND u.nombre_usuario = 'conductor1'
  AND NOT EXISTS (SELECT 1 FROM rutas r WHERE r.fecha = CURDATE() AND r.conductor_id = c.conductor_id);

INSERT INTO paradas_ruta (ruta_id, cliente_id, orden_visita, tipo_parada, hora_estimada, estado)
SELECT r.ruta_id, 1, 1, 'Recolección', '08:30:00', 'Pendiente'
FROM rutas r JOIN conductores c ON c.conductor_id = r.conductor_id
JOIN usuarios u ON u.usuario_id = c.usuario_id
WHERE r.fecha = CURDATE() AND u.nombre_usuario = 'conductor1'
  AND NOT EXISTS (SELECT 1 FROM paradas_ruta p WHERE p.ruta_id = r.ruta_id AND p.cliente_id = 1);

-- ---------------------------------------------------------------------
-- Procedimientos almacenados
-- Los errores de negocio se lanzan con SIGNAL SQLSTATE '45000'; la API
-- los devuelve como 400 con el mismo mensaje.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_login_usuario;
DROP PROCEDURE IF EXISTS sp_login_resultado;
DROP PROCEDURE IF EXISTS sp_registrar_bitacora;
DROP PROCEDURE IF EXISTS sp_listar_tipos_prenda_activos;
DROP PROCEDURE IF EXISTS sp_paradas_recoleccion_conductor;
DROP PROCEDURE IF EXISTS sp_registrar_recoleccion;
DROP PROCEDURE IF EXISTS sp_agregar_detalle_recoleccion;
DROP PROCEDURE IF EXISTS sp_consultar_boleta_recoleccion;
DROP PROCEDURE IF EXISTS sp_consultar_detalle_recoleccion;
DROP PROCEDURE IF EXISTS sp_listar_boletas_recoleccion;
DROP PROCEDURE IF EXISTS sp_confirmar_firma_y_crear_orden;
DROP PROCEDURE IF EXISTS sp_anular_boleta_recoleccion;
DROP PROCEDURE IF EXISTS sp_obtener_firma_boleta;

DELIMITER $$

-- CU01 (autenticación de conductores y clientes): datos del usuario para validar la clave
CREATE PROCEDURE sp_login_usuario(IN p_nombre_usuario VARCHAR(50))
BEGIN
    SELECT u.usuario_id, u.rol_id, r.nombre AS rol, u.cliente_id, u.nombre_usuario,
           u.nombre_completo, u.contrasena_hash, u.activo, u.intentos_fallidos,
           c.conductor_id
    FROM usuarios u
    JOIN roles r ON r.rol_id = u.rol_id
    LEFT JOIN conductores c ON c.usuario_id = u.usuario_id
    WHERE u.nombre_usuario = p_nombre_usuario;
END$$

-- Actualiza el contador de intentos fallidos (p_exitoso = 1 lo reinicia)
CREATE PROCEDURE sp_login_resultado(IN p_usuario_id INT, IN p_exitoso BOOLEAN)
BEGIN
    IF p_exitoso THEN
        UPDATE usuarios SET intentos_fallidos = 0 WHERE usuario_id = p_usuario_id;
    ELSE
        UPDATE usuarios SET intentos_fallidos = intentos_fallidos + 1 WHERE usuario_id = p_usuario_id;
    END IF;
END$$

CREATE PROCEDURE sp_registrar_bitacora(IN p_usuario_id INT, IN p_accion VARCHAR(100), IN p_tabla VARCHAR(50))
BEGIN
    INSERT INTO bitacora (usuario_id, accion, tabla_afectada, fecha_hora)
    VALUES (p_usuario_id, p_accion, p_tabla, NOW());
END$$

-- Lista de prendas para el conteo (P05)
CREATE PROCEDURE sp_listar_tipos_prenda_activos()
BEGIN
    SELECT tipo_prenda_id, nombre, peso_promedio_kg, tratamiento
    FROM tipos_prenda WHERE activo = 1 ORDER BY nombre;
END$$

-- Paradas de recolección del conductor para una fecha (lista "Cliente" de P05)
CREATE PROCEDURE sp_paradas_recoleccion_conductor(IN p_conductor_id INT, IN p_fecha DATE)
BEGIN
    SELECT p.parada_id, p.orden_visita, p.hora_estimada, p.estado,
           r.ruta_id, r.zona, v.placa,
           cl.cliente_id, cl.nombre AS cliente, cl.direccion
    FROM paradas_ruta p
    JOIN rutas r      ON r.ruta_id = p.ruta_id
    JOIN vehiculos v  ON v.vehiculo_id = r.vehiculo_id
    JOIN clientes cl  ON cl.cliente_id = p.cliente_id
    WHERE r.conductor_id = p_conductor_id
      AND r.fecha = p_fecha
      AND p.tipo_parada = 'Recolección'
    ORDER BY p.orden_visita;
END$$

-- CU05/CU06: crea la boleta (encabezado) en estado Pendiente de firma
CREATE PROCEDURE sp_registrar_recoleccion(
    IN p_cliente_id    INT,
    IN p_parada_id     INT,
    IN p_conductor_id  INT,
    IN p_observaciones VARCHAR(255)
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;

    -- 2a. El cliente debe tener contrato vigente
    SELECT COUNT(*) INTO v_existe
    FROM contratos ct JOIN clientes cl ON cl.cliente_id = ct.cliente_id
    WHERE ct.cliente_id = p_cliente_id AND cl.activo = 1
      AND ct.estado = 'Activo'
      AND ct.fecha_inicio <= CURDATE()
      AND (ct.fecha_fin IS NULL OR ct.fecha_fin >= CURDATE());
    IF v_existe = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El cliente no tiene contrato vigente; no se puede registrar la recoleccion.';
    END IF;

    -- La parada (si se envía) debe ser de recolección, de ese cliente y de una ruta del conductor
    IF p_parada_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_existe
        FROM paradas_ruta p JOIN rutas r ON r.ruta_id = p.ruta_id
        WHERE p.parada_id = p_parada_id AND p.cliente_id = p_cliente_id
          AND r.conductor_id = p_conductor_id AND p.tipo_parada = 'Recolección';
        IF v_existe = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La parada no corresponde al cliente o a una ruta de este conductor.';
        END IF;
    END IF;

    INSERT INTO boletas_recoleccion (cliente_id, parada_id, conductor_id, fecha_hora, observaciones, estado)
    VALUES (p_cliente_id, p_parada_id, p_conductor_id, NOW(), p_observaciones, 'Pendiente de firma');

    SET @v_boleta_id = LAST_INSERT_ID();

    -- La parada queda visitada (hora_real sirve para el KPI de puntualidad)
    IF p_parada_id IS NOT NULL THEN
        UPDATE paradas_ruta SET hora_real = COALESCE(hora_real, CURTIME()), estado = 'Recolectada'
        WHERE parada_id = p_parada_id;
    END IF;

    SELECT @v_boleta_id AS boleta_rec_id;
END$$

-- CU05: agrega una línea de detalle (si la prenda se repite, se suma) y actualiza totales
CREATE PROCEDURE sp_agregar_detalle_recoleccion(
    IN p_boleta_rec_id  INT,
    IN p_tipo_prenda_id INT,
    IN p_cantidad       INT,
    IN p_peso_kg        DECIMAL(8,2)
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;

    IF p_cantidad IS NULL OR p_cantidad <= 0 OR p_peso_kg IS NULL OR p_peso_kg <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Las piezas y el peso deben ser mayores que cero.';
    END IF;

    SELECT COUNT(*) INTO v_existe FROM tipos_prenda WHERE tipo_prenda_id = p_tipo_prenda_id AND activo = 1;
    IF v_existe = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El tipo de prenda no existe o esta inactivo.';
    END IF;

    INSERT INTO detalle_recoleccion (boleta_rec_id, tipo_prenda_id, cantidad, peso_kg)
    VALUES (p_boleta_rec_id, p_tipo_prenda_id, p_cantidad, p_peso_kg)
    ON DUPLICATE KEY UPDATE cantidad = cantidad + VALUES(cantidad), peso_kg = peso_kg + VALUES(peso_kg);

    UPDATE boletas_recoleccion b
    SET b.total_piezas  = (SELECT COALESCE(SUM(cantidad),0) FROM detalle_recoleccion WHERE boleta_rec_id = p_boleta_rec_id),
        b.peso_total_kg = (SELECT COALESCE(SUM(peso_kg),0)  FROM detalle_recoleccion WHERE boleta_rec_id = p_boleta_rec_id)
    WHERE b.boleta_rec_id = p_boleta_rec_id;
END$$

-- CU06/CU08: encabezado completo de la boleta (P06 y Formato de impresión 1)
CREATE PROCEDURE sp_consultar_boleta_recoleccion(IN p_boleta_rec_id INT)
BEGIN
    SELECT b.boleta_rec_id, b.fecha_hora, b.estado, b.peso_total_kg, b.total_piezas, b.observaciones,
           b.fecha_firma, b.nombre_firmante, b.firma_hash,
           (b.firma_cliente IS NOT NULL) AS tiene_firma,
           cl.cliente_id, cl.nombre AS cliente, cl.direccion, cl.rtn,
           ct.contrato_id, ct.tipo_tarifa,
           cd.conductor_id, u.nombre_completo AS conductor,
           b.parada_id, r.ruta_id, r.zona, v.placa,
           o.orden_id, o.estado AS estado_orden
    FROM boletas_recoleccion b
    JOIN clientes cl        ON cl.cliente_id = b.cliente_id
    JOIN conductores cd     ON cd.conductor_id = b.conductor_id
    JOIN usuarios u         ON u.usuario_id = cd.usuario_id
    LEFT JOIN paradas_ruta p ON p.parada_id = b.parada_id
    LEFT JOIN rutas r        ON r.ruta_id = p.ruta_id
    LEFT JOIN vehiculos v    ON v.vehiculo_id = r.vehiculo_id
    LEFT JOIN contratos ct   ON ct.contrato_id = (
            SELECT MAX(c2.contrato_id) FROM contratos c2
            WHERE c2.cliente_id = b.cliente_id AND c2.estado = 'Activo')
    LEFT JOIN ordenes_trabajo o ON o.boleta_rec_id = b.boleta_rec_id
    WHERE b.boleta_rec_id = p_boleta_rec_id;
END$$

CREATE PROCEDURE sp_consultar_detalle_recoleccion(IN p_boleta_rec_id INT)
BEGIN
    SELECT d.detalle_rec_id, d.tipo_prenda_id, tp.nombre AS tipo_prenda, tp.tratamiento,
           d.cantidad, d.peso_kg
    FROM detalle_recoleccion d
    JOIN tipos_prenda tp ON tp.tipo_prenda_id = d.tipo_prenda_id
    WHERE d.boleta_rec_id = p_boleta_rec_id
    ORDER BY d.detalle_rec_id;
END$$

-- Firma (imagen) de la boleta, solo cuando se muestra o imprime
CREATE PROCEDURE sp_obtener_firma_boleta(IN p_boleta_rec_id INT)
BEGIN
    SELECT firma_cliente FROM boletas_recoleccion WHERE boleta_rec_id = p_boleta_rec_id;
END$$

-- Lista de boletas con filtros opcionales (NULL = sin filtro)
CREATE PROCEDURE sp_listar_boletas_recoleccion(
    IN p_estado       VARCHAR(20),
    IN p_cliente_id   INT,
    IN p_conductor_id INT,
    IN p_fecha        DATE
)
BEGIN
    SELECT b.boleta_rec_id, b.fecha_hora, b.estado, b.total_piezas, b.peso_total_kg,
           cl.nombre AS cliente, u.nombre_completo AS conductor, o.orden_id
    FROM boletas_recoleccion b
    JOIN clientes cl    ON cl.cliente_id = b.cliente_id
    JOIN conductores cd ON cd.conductor_id = b.conductor_id
    JOIN usuarios u     ON u.usuario_id = cd.usuario_id
    LEFT JOIN ordenes_trabajo o ON o.boleta_rec_id = b.boleta_rec_id
    WHERE (p_estado IS NULL OR b.estado = p_estado)
      AND (p_cliente_id IS NULL OR b.cliente_id = p_cliente_id)
      AND (p_conductor_id IS NULL OR b.conductor_id = p_conductor_id)
      AND (p_fecha IS NULL OR DATE(b.fecha_hora) = p_fecha)
    ORDER BY b.fecha_hora DESC
    LIMIT 200;
END$$

-- CU07: guarda la firma, cambia la boleta a Firmada y crea la orden de trabajo
CREATE PROCEDURE sp_confirmar_firma_y_crear_orden(
    IN p_boleta_rec_id   INT,
    IN p_firma           MEDIUMBLOB,
    IN p_nombre_firmante VARCHAR(100),
    IN p_firma_hash      CHAR(64),
    IN p_usuario_id      INT
)
BEGIN
    DECLARE v_estado VARCHAR(20) DEFAULT NULL;
    DECLARE v_piezas INT DEFAULT 0;

    SELECT estado, total_piezas INTO v_estado, v_piezas
    FROM boletas_recoleccion WHERE boleta_rec_id = p_boleta_rec_id FOR UPDATE;

    IF v_estado IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La boleta no existe.';
    END IF;
    IF v_estado <> 'Pendiente de firma' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden firmar boletas en estado Pendiente de firma.';
    END IF;
    IF v_piezas <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La boleta no tiene detalle de prendas.';
    END IF;
    IF p_firma IS NULL OR LENGTH(p_firma) = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede confirmar sin firma.';
    END IF;

    UPDATE boletas_recoleccion
    SET firma_cliente = p_firma, nombre_firmante = p_nombre_firmante, firma_hash = p_firma_hash,
        fecha_firma = NOW(), estado = 'Firmada'
    WHERE boleta_rec_id = p_boleta_rec_id;

    INSERT INTO ordenes_trabajo (boleta_rec_id, fecha_creacion, fecha_compromiso, prioridad, estado)
    VALUES (p_boleta_rec_id, NOW(), DATE_ADD(CURDATE(), INTERVAL 1 DAY), 'Normal', 'Pendiente');

    SET @v_orden_id = LAST_INSERT_ID();

    INSERT INTO bitacora (usuario_id, accion, tabla_afectada, fecha_hora)
    VALUES (p_usuario_id, CONCAT('Firma boleta ', p_boleta_rec_id, ' y crea orden ', @v_orden_id), 'boletas_recoleccion', NOW());

    SELECT @v_orden_id AS orden_id;
END$$

-- CU07 2a: anula una boleta pendiente (los registros no se borran, regla 4.15.6)
CREATE PROCEDURE sp_anular_boleta_recoleccion(IN p_boleta_rec_id INT, IN p_usuario_id INT, IN p_motivo VARCHAR(100))
BEGIN
    DECLARE v_estado VARCHAR(20) DEFAULT NULL;

    SELECT estado INTO v_estado FROM boletas_recoleccion WHERE boleta_rec_id = p_boleta_rec_id FOR UPDATE;
    IF v_estado IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La boleta no existe.';
    END IF;
    IF v_estado <> 'Pendiente de firma' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden anular boletas pendientes de firma.';
    END IF;

    UPDATE boletas_recoleccion SET estado = 'Anulada' WHERE boleta_rec_id = p_boleta_rec_id;

    INSERT INTO bitacora (usuario_id, accion, tabla_afectada, fecha_hora)
    VALUES (p_usuario_id, LEFT(CONCAT('Anula boleta ', p_boleta_rec_id, ': ', COALESCE(p_motivo,'')), 100), 'boletas_recoleccion', NOW());
END$$

DELIMITER ;
