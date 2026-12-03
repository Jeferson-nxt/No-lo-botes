-- Catálogo de categorías: los mismos ids que la app (Catalog.categories). Se puede ejecutar varias veces.
INSERT INTO categorias (id_categoria, nombre) VALUES
    (1, 'Frutas'),
    (2, 'Verduras'),
    (3, 'Lácteos'),
    (4, 'Carnes'),
    (5, 'Granos'),
    (6, 'Otros')
ON CONFLICT (id_categoria) DO NOTHING;
