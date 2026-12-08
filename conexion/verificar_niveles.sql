/* ===========================================================================
   VERIFICAR COMO QUEDARON LOS NIVELES

   NO ESCRIBE NADA. Son cuatro SELECT.

   Dos cosas a confirmar:

   1) Que el arbol nuevo se haya cargado entero. El error que viste fue en el
      paso 1 de sembrar_niveles.sql; los pasos 2, 3 y 4 son lotes aparte y
      deberian haber corrido igual, pero hay que verlo.

   2) Como guarda dbo.productos la clasificacion. Mi comprobacion de
      seguridad pregunto por las columnas 'nivel' y 'codigo' y no existen con
      ese nombre. Necesito los nombres reales para que esa proteccion sirva
      la proxima vez.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------- 1
   Cuantos nivel quedaron. Tiene que dar 4, 18, 41, 97 y 81. */
SELECT 'CUANTOS HAY' AS control, 1 AS nivel, 'Familia' AS nombre, COUNT(*) AS cuantos FROM dbo.familia
UNION ALL SELECT 'CUANTOS HAY', 2, 'Categoria', COUNT(*) FROM dbo.categoria
UNION ALL SELECT 'CUANTOS HAY', 3, 'Conjunto',  COUNT(*) FROM dbo.conjunto
UNION ALL SELECT 'CUANTOS HAY', 4, 'Grupo',     COUNT(*) FROM dbo.grupo
UNION ALL SELECT 'CUANTOS HAY', 5, 'Sub',       COUNT(*) FROM dbo.sub
ORDER BY nivel;
GO

/* ---------------------------------------------------------------- 2
   Huerfanos. Tiene que salir VACIO.

   Un hijo sin padre corta la rama entera: jstree descarta el nodo y todo lo
   que cuelga de el, sin decir nada. */
SELECT 'HUERFANOS (debe salir vacio)' AS control, 'categoria' AS tabla, c.codcat AS codigo, c.nomcat AS nombre
FROM dbo.categoria c WHERE NOT EXISTS (SELECT 1 FROM dbo.familia  p WHERE p.codfam = c.codfam)
UNION ALL
SELECT 'HUERFANOS (debe salir vacio)', 'conjunto', j.codcon, j.nomcon
FROM dbo.conjunto  j WHERE NOT EXISTS (SELECT 1 FROM dbo.categoria p WHERE p.codcat = j.codcat)
UNION ALL
SELECT 'HUERFANOS (debe salir vacio)', 'grupo', g.codgru, g.nomgru
FROM dbo.grupo     g WHERE NOT EXISTS (SELECT 1 FROM dbo.conjunto  p WHERE p.codcon = g.codcon)
UNION ALL
SELECT 'HUERFANOS (debe salir vacio)', 'sub', s.codsub, s.nomsub
FROM dbo.sub       s WHERE NOT EXISTS (SELECT 1 FROM dbo.grupo     p WHERE p.codgru = s.codgru);
GO

/* ---------------------------------------------------------------- 3
   Las familias con sus categorias y conjuntos, para mirar que quedo.
   Deberian verse Salud Animal, Alimentos, Accesorios y Equipamiento y
   Servicios Clinicos, con las tildes bien puestas. */
SELECT 'EL ARBOL, PRIMEROS TRES NIVELES' AS control,
       fa.nomfam AS familia, ca.nomcat AS categoria, co.nomcon AS conjunto,
       (SELECT COUNT(*) FROM dbo.grupo g WHERE g.codcon = co.codcon) AS grupos
FROM dbo.familia fa
LEFT JOIN dbo.categoria ca ON ca.codfam = fa.codfam
LEFT JOIN dbo.conjunto  co ON co.codcat = ca.codcat
ORDER BY fa.nomfam, ca.nomcat, co.nomcon;
GO

/* ---------------------------------------------------------------- 4
   TODAS las columnas de dbo.productos.

   Se piden todas y no solo las que me imagino: justamente el problema fue
   suponer que se llamaban 'nivel' y 'codigo'. Con la lista entera a la vista
   identifico cuales son las de la clasificacion y arreglo la proteccion del
   script para que la proxima vez frene de verdad si hay productos colgando.

   Son unas 48 columnas; no hace falta que las leas, solo mandamelas. */
SELECT 'COLUMNAS DE productos' AS control,
       c.column_id AS orden,
       c.name      AS columna,
       ty.name     AS tipo,
       CASE WHEN c.is_nullable = 1 THEN 'NULL' ELSE 'NOT NULL' END AS acepta_null
FROM sys.columns c
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.productos')
ORDER BY c.column_id;
GO

/* ---------------------------------------------------------------- 5
   El cuerpo del procedimiento que guarda productos.

   No esta en ningun .sql del proyecto -viene del sistema original-, asi que
   es la unica forma de ver en que columnas escribe @nivel y @codigo. */
SELECT 'DONDE ESCRIBE nivel Y codigo' AS control,
       OBJECT_DEFINITION(OBJECT_ID('dbo.GuardarActualizarProducto')) AS cuerpo;
GO
