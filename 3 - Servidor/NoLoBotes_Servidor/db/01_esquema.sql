-- =====================================================================================
-- NoLoBotes · base de datos del servidor (PostgreSQL 13 o superior)
-- Respaldo del inventario de alimentos del hogar. Mismo modelo que Room en el teléfono:
-- categorias → alimentos → movimientos (retiros). Cada familia ve solo sus datos.
-- Se puede ejecutar varias veces y actualiza sin perder datos una base anterior a las cuentas.
-- =====================================================================================

-- Catálogo fijo: los mismos 6 ids que Catalog.categories en la app.
CREATE TABLE IF NOT EXISTS categorias (
    id_categoria SMALLINT    PRIMARY KEY,
    nombre       VARCHAR(30) NOT NULL UNIQUE
);

-- Una cuenta por familia (RF-23). Entra con su contraseña, con Firebase Authentication
-- o con las dos: por eso clave_hash y uid_firebase son opcionales por separado, pero el
-- CHECK exige al menos una. Una familia sin ninguna credencial no podría volver a entrar.
CREATE TABLE IF NOT EXISTS familias (
    id_familia   UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre       VARCHAR(60)  NOT NULL,
    correo       VARCHAR(120) NOT NULL UNIQUE,
    clave_hash   TEXT,
    uid_firebase TEXT,
    creado_en    TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT ck_familias_nombre       CHECK (length(btrim(nombre)) > 0),
    CONSTRAINT ck_familias_correo       CHECK (correo = lower(correo)),
    CONSTRAINT ck_familias_credencial   CHECK (clave_hash IS NOT NULL OR uid_firebase IS NOT NULL),
    CONSTRAINT uq_familias_uid_firebase UNIQUE (uid_firebase)
);

-- Cada integrante de la familia. Permite saber quién registró o usó cada alimento.
CREATE TABLE IF NOT EXISTS perfiles (
    id_perfil  UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    id_familia UUID        NOT NULL REFERENCES familias (id_familia) ON DELETE CASCADE,
    nombre     VARCHAR(30) NOT NULL,
    creado_en  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_perfiles_familia UNIQUE (id_familia, id_perfil),
    CONSTRAINT ck_perfiles_nombre CHECK (length(btrim(nombre)) > 0)
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_perfiles_nombre ON perfiles (id_familia, lower(nombre));

-- Se guarda el hash del token, nunca el token: una copia de esta tabla no sirve para entrar.
CREATE TABLE IF NOT EXISTS sesiones (
    token_hash CHAR(64)    PRIMARY KEY,
    id_familia UUID        NOT NULL REFERENCES familias (id_familia) ON DELETE CASCADE,
    creado_en  TIMESTAMPTZ NOT NULL DEFAULT now(),
    expira_en  TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_sesiones_familia ON sesiones (id_familia);

-- El id lo genera el teléfono (UUID) para poder registrar sin conexión y subirlo después.
-- La llave incluye la familia: el mismo UUID en dos familias son dos alimentos distintos.
CREATE TABLE IF NOT EXISTS alimentos (
    id_alimento        UUID          NOT NULL DEFAULT gen_random_uuid(),
    id_familia         UUID          NOT NULL REFERENCES familias (id_familia) ON DELETE RESTRICT,
    id_categoria       SMALLINT      NOT NULL REFERENCES categorias (id_categoria) ON DELETE RESTRICT,
    id_perfil_registro UUID,
    nombre             VARCHAR(80)   NOT NULL,
    cantidad           NUMERIC(12,3) NOT NULL,
    unidad             VARCHAR(10)   NOT NULL,
    ubicacion          VARCHAR(20)   NOT NULL,
    fecha_ingreso      DATE          NOT NULL,
    fecha_vencimiento  DATE          NOT NULL,
    activo             BOOLEAN       NOT NULL DEFAULT TRUE,
    creado_en          TIMESTAMPTZ   NOT NULL DEFAULT now(),
    actualizado_en     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT alimentos_pkey         PRIMARY KEY (id_familia, id_alimento),
    CONSTRAINT ck_alimentos_nombre    CHECK (length(btrim(nombre)) > 0),
    CONSTRAINT ck_alimentos_cantidad  CHECK (cantidad > 0),                                       -- RN-02
    CONSTRAINT ck_alimentos_unidad    CHECK (unidad IN ('unidad', 'kg', 'g', 'L', 'ml')),
    CONSTRAINT ck_alimentos_ubicacion CHECK (ubicacion IN ('Despensa', 'Refrigerador', 'Congelador')),
    CONSTRAINT ck_alimentos_fechas    CHECK (fecha_vencimiento >= fecha_ingreso)                  -- RN-03
);

-- Cada retiro (total o parcial) con su destino y quién lo hizo.
-- RESTRICT: un alimento con retiros no se puede borrar (RN-07).
CREATE TABLE IF NOT EXISTS movimientos (
    id_movimiento   UUID          NOT NULL DEFAULT gen_random_uuid(),
    id_familia      UUID          NOT NULL REFERENCES familias (id_familia) ON DELETE RESTRICT,
    id_alimento     UUID          NOT NULL,
    id_perfil       UUID,
    nombre_alimento VARCHAR(80)   NOT NULL,
    cantidad        NUMERIC(12,3) NOT NULL,
    unidad          VARCHAR(10)   NOT NULL,
    destino         VARCHAR(15)   NOT NULL,
    fecha           TIMESTAMPTZ   NOT NULL,
    registrado_en   TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT movimientos_pkey        PRIMARY KEY (id_familia, id_movimiento),
    CONSTRAINT ck_movimientos_cantidad CHECK (cantidad > 0),
    CONSTRAINT ck_movimientos_unidad   CHECK (unidad IN ('unidad', 'kg', 'g', 'L', 'ml')),
    CONSTRAINT ck_movimientos_destino  CHECK (destino IN ('CONSUMIDO', 'USADO', 'REGALADO', 'DESPERDICIADO'))
);

-- Actualización de bases creadas antes de las cuentas: sus datos pasan a la familia de demostración.
-- Su clave queda inservible hasta cargar 03_ejemplos.sql. El autor de esos datos queda desconocido (NULL).
ALTER TABLE alimentos   ADD COLUMN IF NOT EXISTS id_familia UUID REFERENCES familias (id_familia) ON DELETE RESTRICT;
ALTER TABLE alimentos   ADD COLUMN IF NOT EXISTS id_perfil_registro UUID;
ALTER TABLE movimientos ADD COLUMN IF NOT EXISTS id_familia UUID REFERENCES familias (id_familia) ON DELETE RESTRICT;
ALTER TABLE movimientos ADD COLUMN IF NOT EXISTS id_perfil UUID;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM alimentos WHERE id_familia IS NULL) THEN
        INSERT INTO familias (id_familia, nombre, correo, clave_hash)
        VALUES ('a0a0a0a0-0003-4f00-8a00-000000000001', 'Familia Demo', 'demo@nolobotes.test', '!')
        ON CONFLICT (id_familia) DO NOTHING;
        UPDATE alimentos SET id_familia = 'a0a0a0a0-0003-4f00-8a00-000000000001' WHERE id_familia IS NULL;
    END IF;
    UPDATE movimientos m SET id_familia = a.id_familia
    FROM alimentos a
    WHERE m.id_familia IS NULL AND a.id_alimento = m.id_alimento;
END $$;

ALTER TABLE alimentos   ALTER COLUMN id_familia SET NOT NULL;
ALTER TABLE movimientos ALTER COLUMN id_familia SET NOT NULL;

-- Actualización de bases creadas antes de Firebase Authentication. Las familias que ya
-- existen conservan su contraseña y pueden vincular Firebase después; ninguna se queda
-- sin credencial, así que el CHECK se puede agregar sin tocar los datos.
ALTER TABLE familias ADD COLUMN IF NOT EXISTS uid_firebase TEXT;
ALTER TABLE familias ALTER COLUMN clave_hash DROP NOT NULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'uq_familias_uid_firebase') THEN
        ALTER TABLE familias ADD CONSTRAINT uq_familias_uid_firebase UNIQUE (uid_firebase);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'ck_familias_credencial') THEN
        ALTER TABLE familias ADD CONSTRAINT ck_familias_credencial
            CHECK (clave_hash IS NOT NULL OR uid_firebase IS NOT NULL);
    END IF;
END $$;

-- Llaves por familia: la base impide que un retiro o un autor apunten a datos de otra familia.
-- La foto apunta a la llave de alimentos, que se vuelve a construir aquí abajo: se suelta
-- primero, o PostgreSQL no deja borrar esa llave. Se agrega de nuevo al final del bloque.
ALTER TABLE IF EXISTS fotos_alimento
    DROP CONSTRAINT IF EXISTS fk_fotos_alimento;
ALTER TABLE movimientos
    DROP CONSTRAINT IF EXISTS movimientos_id_alimento_fkey,
    DROP CONSTRAINT IF EXISTS fk_movimientos_alimento,
    DROP CONSTRAINT IF EXISTS fk_movimientos_perfil,
    DROP CONSTRAINT IF EXISTS movimientos_pkey;
ALTER TABLE alimentos
    DROP CONSTRAINT IF EXISTS fk_alimentos_perfil,
    DROP CONSTRAINT IF EXISTS alimentos_pkey;
ALTER TABLE alimentos
    ADD CONSTRAINT alimentos_pkey PRIMARY KEY (id_familia, id_alimento),
    ADD CONSTRAINT fk_alimentos_perfil FOREIGN KEY (id_familia, id_perfil_registro)
        REFERENCES perfiles (id_familia, id_perfil) ON DELETE RESTRICT;
ALTER TABLE movimientos
    ADD CONSTRAINT movimientos_pkey PRIMARY KEY (id_familia, id_movimiento),
    ADD CONSTRAINT fk_movimientos_alimento FOREIGN KEY (id_familia, id_alimento)
        REFERENCES alimentos (id_familia, id_alimento) ON DELETE RESTRICT,
    ADD CONSTRAINT fk_movimientos_perfil FOREIGN KEY (id_familia, id_perfil)
        REFERENCES perfiles (id_familia, id_perfil) ON DELETE RESTRICT;

-- Una foto opcional por alimento (RF-41). Va en su propia tabla y no dentro de "alimentos"
-- porque los bytes pesan y el inventario se consulta constantemente: así ningún SELECT del
-- listado arrastra las imágenes. Se crea después de reconstruir la llave de alimentos, que es
-- a la que apunta. El CHECK de tamaño es la última defensa; el límite real lo pone Express.
CREATE TABLE IF NOT EXISTS fotos_alimento (
    id_familia     UUID        NOT NULL,
    id_alimento    UUID        NOT NULL,
    tipo           VARCHAR(20) NOT NULL,
    bytes          BYTEA       NOT NULL,
    actualizada_en TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT fotos_alimento_pkey PRIMARY KEY (id_familia, id_alimento),
    CONSTRAINT ck_fotos_tipo   CHECK (tipo IN ('image/jpeg', 'image/png', 'image/webp')),
    CONSTRAINT ck_fotos_tamano CHECK (octet_length(bytes) BETWEEN 1 AND 2097152)
);

DO $$
BEGIN
    -- Borrar el alimento se lleva su foto. Solo se agrega si alimentos ya tiene su llave compuesta,
    -- para que una base antigua a medio actualizar no haga fallar todo el script.
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_fotos_alimento')
       AND EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'alimentos_pkey') THEN
        ALTER TABLE fotos_alimento ADD CONSTRAINT fk_fotos_alimento
            FOREIGN KEY (id_familia, id_alimento)
            REFERENCES alimentos (id_familia, id_alimento) ON DELETE CASCADE;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_alimentos_activo_vencimiento ON alimentos (activo, fecha_vencimiento);
CREATE INDEX IF NOT EXISTS ix_alimentos_categoria ON alimentos (id_categoria);
CREATE INDEX IF NOT EXISTS ix_alimentos_familia ON alimentos (id_familia, activo, fecha_vencimiento);
CREATE INDEX IF NOT EXISTS ix_movimientos_alimento ON movimientos (id_alimento);
CREATE INDEX IF NOT EXISTS ix_movimientos_fecha ON movimientos (fecha);
CREATE INDEX IF NOT EXISTS ix_movimientos_familia ON movimientos (id_familia, fecha);

-- actualizado_en lo pone la base en cada UPDATE: no depende de que el cliente lo envíe.
CREATE OR REPLACE FUNCTION fn_marcar_actualizado() RETURNS trigger AS $$
BEGIN
    NEW.actualizado_en := now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_alimentos_actualizado ON alimentos;
CREATE TRIGGER trg_alimentos_actualizado
    BEFORE UPDATE ON alimentos
    FOR EACH ROW EXECUTE FUNCTION fn_marcar_actualizado();

-- Estado de cada alimento activo (RN-04), calculado con la fecha del servidor.
CREATE OR REPLACE VIEW v_alimentos_estado AS
SELECT a.id_alimento,
       a.nombre,
       c.nombre AS categoria,
       a.cantidad,
       a.unidad,
       a.ubicacion,
       a.fecha_vencimiento,
       a.fecha_vencimiento - CURRENT_DATE AS dias_restantes,
       CASE
           WHEN a.fecha_vencimiento < CURRENT_DATE THEN 'VENCIDO'
           WHEN a.fecha_vencimiento = CURRENT_DATE THEN 'VENCE_HOY'
           WHEN a.fecha_vencimiento <= CURRENT_DATE + 2 THEN 'VENCE_PRONTO'
           ELSE 'CON_TIEMPO'
       END AS estado,
       a.id_familia
FROM alimentos a
JOIN categorias c ON c.id_categoria = a.id_categoria
WHERE a.activo;

-- Indicador ODS 12.3 por familia y mes (RN-15): aprovechado = consumido + usado + regalado.
CREATE OR REPLACE VIEW v_impacto_mensual AS
SELECT to_char(date_trunc('month', fecha AT TIME ZONE 'America/Lima'), 'YYYY-MM') AS mes,
       count(*)                                                AS retiros,
       count(*) FILTER (WHERE destino <> 'DESPERDICIADO')      AS aprovechados,
       count(*) FILTER (WHERE destino = 'DESPERDICIADO')       AS desperdiciados,
       round(100.0 * count(*) FILTER (WHERE destino <> 'DESPERDICIADO') / count(*))::int AS porcentaje_aprovechado,
       id_familia
FROM movimientos
GROUP BY 1, id_familia;
