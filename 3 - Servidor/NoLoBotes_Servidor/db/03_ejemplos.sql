-- Datos de ejemplo para la demostración. Las fechas son relativas a hoy para que haya
-- alimentos vencidos, por vencer y con tiempo. Se puede ejecutar varias veces.

-- Cuenta de demostración: demo@nolobotes.test / Demo1234. Solo para desarrollo.
INSERT INTO familias (id_familia, nombre, correo, clave_hash) VALUES
    ('a0a0a0a0-0003-4f00-8a00-000000000001', 'Familia Demo', 'demo@nolobotes.test',
     'scrypt$65536$8$1$PbHrmwkbwVxS9c+ZNn6MKw==$yvy3SmTvHrRSbn2P4IEt8OuFs/Q527dWZeFYLllcoRI=')
ON CONFLICT (id_familia) DO UPDATE SET clave_hash = EXCLUDED.clave_hash;

INSERT INTO perfiles (id_perfil, id_familia, nombre) VALUES
    ('b0b0b0b0-0003-4f00-8a00-000000000001', 'a0a0a0a0-0003-4f00-8a00-000000000001', 'Ana'),
    ('b0b0b0b0-0003-4f00-8a00-000000000002', 'a0a0a0a0-0003-4f00-8a00-000000000001', 'Luis'),
    ('b0b0b0b0-0003-4f00-8a00-000000000003', 'a0a0a0a0-0003-4f00-8a00-000000000001', 'Sofía')
ON CONFLICT (id_perfil) DO NOTHING;

INSERT INTO alimentos (id_alimento, id_familia, id_categoria, id_perfil_registro, nombre, cantidad, unidad, ubicacion, fecha_ingreso, fecha_vencimiento, activo) VALUES
    ('7f1c2a10-0001-4a8e-9b1a-000000000001', 'a0a0a0a0-0003-4f00-8a00-000000000001', 3, 'b0b0b0b0-0003-4f00-8a00-000000000001', 'Leche evaporada',  2,   'unidad', 'Despensa',     CURRENT_DATE - 10, CURRENT_DATE + 1,   TRUE),
    ('7f1c2a10-0001-4a8e-9b1a-000000000002', 'a0a0a0a0-0003-4f00-8a00-000000000001', 3, 'b0b0b0b0-0003-4f00-8a00-000000000002', 'Yogur natural',    1,   'L',      'Refrigerador', CURRENT_DATE - 8,  CURRENT_DATE - 1,   TRUE),
    ('7f1c2a10-0001-4a8e-9b1a-000000000003', 'a0a0a0a0-0003-4f00-8a00-000000000001', 2, 'b0b0b0b0-0003-4f00-8a00-000000000003', 'Tomate',           1.5, 'kg',     'Refrigerador', CURRENT_DATE - 3,  CURRENT_DATE + 2,   TRUE),
    ('7f1c2a10-0001-4a8e-9b1a-000000000004', 'a0a0a0a0-0003-4f00-8a00-000000000001', 1, 'b0b0b0b0-0003-4f00-8a00-000000000001', 'Plátano',          6,   'unidad', 'Despensa',     CURRENT_DATE - 2,  CURRENT_DATE + 4,   TRUE),
    ('7f1c2a10-0001-4a8e-9b1a-000000000005', 'a0a0a0a0-0003-4f00-8a00-000000000001', 4, 'b0b0b0b0-0003-4f00-8a00-000000000002', 'Pechuga de pollo', 1,   'kg',     'Congelador',   CURRENT_DATE - 1,  CURRENT_DATE + 30,  TRUE),
    ('7f1c2a10-0001-4a8e-9b1a-000000000006', 'a0a0a0a0-0003-4f00-8a00-000000000001', 5, 'b0b0b0b0-0003-4f00-8a00-000000000001', 'Arroz',            5,   'kg',     'Despensa',     CURRENT_DATE - 20, CURRENT_DATE + 180, TRUE),
    ('7f1c2a10-0001-4a8e-9b1a-000000000007', 'a0a0a0a0-0003-4f00-8a00-000000000001', 5, 'b0b0b0b0-0003-4f00-8a00-000000000003', 'Pan de molde',     0.5, 'unidad', 'Despensa',     CURRENT_DATE - 9,  CURRENT_DATE - 2,   FALSE)
-- Al repetirlo, las fechas se vuelven a calcular desde hoy: así la demostración siempre
-- tiene algo vencido, algo por vencer y algo con tiempo, y no todo vencido con los meses.
ON CONFLICT (id_familia, id_alimento) DO UPDATE SET
    id_perfil_registro = COALESCE(alimentos.id_perfil_registro, EXCLUDED.id_perfil_registro),
    fecha_ingreso      = EXCLUDED.fecha_ingreso,
    fecha_vencimiento  = EXCLUDED.fecha_vencimiento;

-- El pan de molde ya salió del inventario: Luis comió una parte y Sofía botó el resto.
INSERT INTO movimientos (id_movimiento, id_familia, id_alimento, id_perfil, nombre_alimento, cantidad, unidad, destino, fecha) VALUES
    ('3b9e5c20-0002-4c7d-8e2f-000000000001', 'a0a0a0a0-0003-4f00-8a00-000000000001', '7f1c2a10-0001-4a8e-9b1a-000000000007', 'b0b0b0b0-0003-4f00-8a00-000000000002', 'Pan de molde', 0.5, 'unidad', 'CONSUMIDO',     now() - interval '4 days'),
    ('3b9e5c20-0002-4c7d-8e2f-000000000002', 'a0a0a0a0-0003-4f00-8a00-000000000001', '7f1c2a10-0001-4a8e-9b1a-000000000007', 'b0b0b0b0-0003-4f00-8a00-000000000003', 'Pan de molde', 0.5, 'unidad', 'DESPERDICIADO', now() - interval '2 days')
ON CONFLICT (id_familia, id_movimiento) DO UPDATE SET id_perfil = EXCLUDED.id_perfil
WHERE movimientos.id_perfil IS NULL;
