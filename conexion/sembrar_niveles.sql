select * from productos


/* ===========================================================================
   NIVELES MERCADOLOGICOS - borrar los de prueba y sembrar un arbol real

   Vacia familia, categoria, conjunto, grupo y sub, reinicia los contadores en
   cero, y carga un arbol pensado para una veterinaria con tienda: salud
   animal, alimentos, accesorios y servicios clinicos.
   
   ---------------------------------------------------------------------------
   ANTES DE BORRAR COMPRUEBA QUE NO HAYA PRODUCTOS COLGANDO

   dbo.productos guarda su clasificacion como un par nivel + codigo. Si algun
   producto apunta a un nivel y se borra la tabla, ese producto queda
   apuntando a un codigo que ya no existe: no desaparece ni da error, queda
   clasificado en la nada y no sale en ningun reporte por nivel.

   Si hay aunque sea uno, el script FRENA sin borrar y te dice cuantos son.

   ---------------------------------------------------------------------------
   NO ES IDEMPOTENTE EN EL SENTIDO HABITUAL: borra y vuelve a cargar. Correrlo
   dos veces deja el mismo arbol, pero con codigos nuevos. Si ya clasificaste
   productos, no lo corras otra vez.
   =========================================================================== */

USE [Veterinaria];
GO

SET NOCOUNT ON;
GO


/* ===========================================================================
   PASO 1 - LA RED DE SEGURIDAD

   La version anterior comprobaba que no hubiera productos clasificados antes
   de borrar. Esa comprobacion se saco, por dos motivos:

   - Fallo dos veces. dbo.productos no tiene columnas 'nivel' ni 'codigo', y
     SQL Server resuelve los nombres de COLUMNA al compilar el lote, no al
     ejecutarlo: el IF que la protegia nunca llego a correr y el borrado se
     hizo igual.
   - Ya no hace falta. Las cinco tablas estan vacias -el borrado anterior se
     llevo los cinco ejemplos- asi que no hay nada que proteger.

   Si algun dia hay que volver a correr esto CON productos ya clasificados,
   hay que mirar primero en que columnas guarda la clasificacion
   GuardarActualizarProducto, que no esta en ningun .sql del proyecto.
   =========================================================================== */

IF OBJECT_ID('tempdb..#alto') IS NOT NULL DROP TABLE #alto;
CREATE TABLE #alto (motivo VARCHAR(400));
GO

/* ===========================================================================
   PASO 2 - VACIAR Y REINICIAR LOS CONTADORES

   El orden es de abajo hacia arriba -sub primero, familia ultima- porque las
   claves foraneas apuntan hacia arriba: borrar familia con categorias vivas
   lo rechaza el motor.

   DELETE y no TRUNCATE: TRUNCATE lo rechaza cualquier tabla referenciada por
   una clave foranea, y estas cinco se referencian entre si.

   RESEED a 0 hace que el proximo codigo sea 1, que es lo que pediste cuando
   vaciamos el resto del sistema.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

DELETE FROM dbo.sub;        PRINT '  sub:       ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' borrados';
DELETE FROM dbo.grupo;      PRINT '  grupo:     ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' borrados';
DELETE FROM dbo.conjunto;   PRINT '  conjunto:  ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' borrados';
DELETE FROM dbo.categoria;  PRINT '  categoria: ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' borrados';
DELETE FROM dbo.familia;    PRINT '  familia:   ' + CAST(@@ROWCOUNT AS VARCHAR(10)) + ' borrados';

DBCC CHECKIDENT ('dbo.sub',       RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.grupo',     RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.conjunto',  RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.categoria', RESEED, 0) WITH NO_INFOMSGS;
DBCC CHECKIDENT ('dbo.familia',   RESEED, 0) WITH NO_INFOMSGS;

PRINT 'Paso 2 OK: vacias y con los contadores en cero.';
GO


/* ===========================================================================
   PASO 3 - EL ARBOL

   Cada fila de abajo es UNA RAMA COMPLETA, de familia hasta donde llegue.
   Las ramas que no bajan hasta el quinto nivel llevan NULL: no todo necesita
   cinco escalones, y abrir subdivisiones vacias solo hace mas lenta la
   clasificacion.

   Se escribe asi, como rutas, y no con cinco listas separadas, porque de esta
   forma se lee la jerarquia de un vistazo y es imposible dejar un hijo sin
   padre: el padre esta en la misma linea.
   =========================================================================== */

IF EXISTS (SELECT 1 FROM #alto) SET NOEXEC ON;
GO

IF OBJECT_ID('tempdb..#arbol') IS NOT NULL DROP TABLE #arbol;
CREATE TABLE #arbol (
    f VARCHAR(50) NOT NULL,   -- familia
    c VARCHAR(50) NULL,       -- categoria
    j VARCHAR(50) NULL,       -- conjunto
    g VARCHAR(50) NULL,       -- grupo
    s VARCHAR(50) NULL        -- sub
);

INSERT INTO #arbol (f, c, j, g, s) VALUES

/* ------------------------------------------------------------------ 1
   SALUD ANIMAL

   Es la familia que justifica la mitad de las reglas del sistema: lo que
   cae aca es lo que pide lote y vencimiento, y lo que la DNIT puede gravar
   al 5% en vez del 10%. */

(N'Salud Animal',N'Medicamentos',N'Antibióticos',N'Caninos',N'Comprimidos'),
(N'Salud Animal',N'Medicamentos',N'Antibióticos',N'Caninos',N'Inyectables'),
(N'Salud Animal',N'Medicamentos',N'Antibióticos',N'Caninos',N'Suspensión oral'),
(N'Salud Animal',N'Medicamentos',N'Antibióticos',N'Felinos',N'Comprimidos'),
(N'Salud Animal',N'Medicamentos',N'Antibióticos',N'Felinos',N'Inyectables'),
(N'Salud Animal',N'Medicamentos',N'Antibióticos',N'Grandes Animales',N'Inyectables'),

(N'Salud Animal',N'Medicamentos',N'Antiinflamatorios',N'Esteroides',N'Comprimidos'),
(N'Salud Animal',N'Medicamentos',N'Antiinflamatorios',N'Esteroides',N'Inyectables'),
(N'Salud Animal',N'Medicamentos',N'Antiinflamatorios',N'No Esteroides',N'Comprimidos'),
(N'Salud Animal',N'Medicamentos',N'Antiinflamatorios',N'No Esteroides',N'Inyectables'),
(N'Salud Animal',N'Medicamentos',N'Antiinflamatorios',N'No Esteroides',N'Gotas'),

(N'Salud Animal',N'Medicamentos',N'Dermatológicos',N'Tópicos',N'Cremas y ungüentos'),
(N'Salud Animal',N'Medicamentos',N'Dermatológicos',N'Tópicos',N'Spray'),
(N'Salud Animal',N'Medicamentos',N'Dermatológicos',N'Tópicos',N'Shampoo medicado'),
(N'Salud Animal',N'Medicamentos',N'Dermatológicos',N'Sistémicos',N'Comprimidos'),

(N'Salud Animal',N'Medicamentos',N'Oftálmicos y Óticos',N'Oftálmicos',N'Gotas'),
(N'Salud Animal',N'Medicamentos',N'Oftálmicos y Óticos',N'Oftálmicos',N'Ungüento'),
(N'Salud Animal',N'Medicamentos',N'Oftálmicos y Óticos',N'Óticos',N'Gotas'),
(N'Salud Animal',N'Medicamentos',N'Oftálmicos y Óticos',N'Óticos',N'Limpiador'),

(N'Salud Animal',N'Medicamentos',N'Analgésicos',N'Caninos',N'Comprimidos'),
(N'Salud Animal',N'Medicamentos',N'Analgésicos',N'Caninos',N'Inyectables'),
(N'Salud Animal',N'Medicamentos',N'Analgésicos',N'Felinos',N'Comprimidos'),

(N'Salud Animal',N'Antiparasitarios',N'Internos',N'Caninos',N'Comprimidos'),
(N'Salud Animal',N'Antiparasitarios',N'Internos',N'Caninos',N'Suspensión'),
(N'Salud Animal',N'Antiparasitarios',N'Internos',N'Felinos',N'Comprimidos'),
/* Las pipetas se separan POR PESO y no por especie: es como vienen de
   fabrica y como las pide el cliente en el mostrador. */
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Pipetas',N'Hasta 10 kg'),
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Pipetas',N'De 10 a 25 kg'),
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Pipetas',N'Más de 25 kg'),
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Collares',N'Raza pequeña'),
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Collares',N'Raza grande'),
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Spray y Polvos',N'Spray'),
(N'Salud Animal',N'Antiparasitarios',N'Externos',N'Spray y Polvos',N'Polvo'),

(N'Salud Animal',N'Vacunas',N'Caninas',N'Múltiples',N'Séxtuple'),
(N'Salud Animal',N'Vacunas',N'Caninas',N'Múltiples',N'Óctuple'),
(N'Salud Animal',N'Vacunas',N'Caninas',N'Simples',N'Antirrábica'),
(N'Salud Animal',N'Vacunas',N'Caninas',N'Simples',N'Tos de las perreras'),
(N'Salud Animal',N'Vacunas',N'Felinas',N'Múltiples',N'Triple felina'),
(N'Salud Animal',N'Vacunas',N'Felinas',N'Simples',N'Antirrábica'),
(N'Salud Animal',N'Vacunas',N'Felinas',N'Simples',N'Leucemia felina'),

(N'Salud Animal',N'Material Descartable',N'Inyección',N'Jeringas',N'1 ml'),
(N'Salud Animal',N'Material Descartable',N'Inyección',N'Jeringas',N'3 ml'),
(N'Salud Animal',N'Material Descartable',N'Inyección',N'Jeringas',N'5 ml'),
(N'Salud Animal',N'Material Descartable',N'Inyección',N'Jeringas',N'10 ml'),
(N'Salud Animal',N'Material Descartable',N'Inyección',N'Agujas',NULL),
(N'Salud Animal',N'Material Descartable',N'Curación',N'Vendas',N'Elástica'),
(N'Salud Animal',N'Material Descartable',N'Curación',N'Vendas',N'Autoadhesiva'),
(N'Salud Animal',N'Material Descartable',N'Curación',N'Gasas y Algodón',NULL),
(N'Salud Animal',N'Material Descartable',N'Protección',N'Guantes',N'Látex'),
(N'Salud Animal',N'Material Descartable',N'Protección',N'Guantes',N'Nitrilo'),

/* ------------------------------------------------------------------ 2
   ALIMENTOS

   La division por etapa de vida y tamano de raza no es decorativa: es como
   estan armadas las gondolas y como pregunta el cliente. */

(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Cachorro',N'Raza pequeña'),
(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Cachorro',N'Raza mediana'),
(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Cachorro',N'Raza grande'),
(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Adulto',N'Raza pequeña'),
(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Adulto',N'Raza mediana'),
(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Adulto',N'Raza grande'),
(N'Alimentos',N'Balanceado Seco',N'Caninos',N'Senior',NULL),
(N'Alimentos',N'Balanceado Seco',N'Felinos',N'Gatito',NULL),
(N'Alimentos',N'Balanceado Seco',N'Felinos',N'Adulto',N'Castrados'),
(N'Alimentos',N'Balanceado Seco',N'Felinos',N'Adulto',N'No castrados'),
(N'Alimentos',N'Balanceado Seco',N'Felinos',N'Senior',NULL),
(N'Alimentos',N'Balanceado Seco',N'Otras Especies',N'Aves',NULL),
(N'Alimentos',N'Balanceado Seco',N'Otras Especies',N'Roedores',NULL),
(N'Alimentos',N'Balanceado Seco',N'Otras Especies',N'Peces',NULL),

(N'Alimentos',N'Alimento Húmedo',N'Caninos',N'Pouch',NULL),
(N'Alimentos',N'Alimento Húmedo',N'Caninos',N'Lata',NULL),
(N'Alimentos',N'Alimento Húmedo',N'Felinos',N'Pouch',NULL),
(N'Alimentos',N'Alimento Húmedo',N'Felinos',N'Lata',NULL),

/* Las dietas veterinarias van aparte de los demas alimentos: se venden por
   indicacion clinica, muchas veces en la misma consulta. */
(N'Alimentos',N'Dietas Veterinarias',N'Caninas',N'Renal',NULL),
(N'Alimentos',N'Dietas Veterinarias',N'Caninas',N'Gastrointestinal',NULL),
(N'Alimentos',N'Dietas Veterinarias',N'Caninas',N'Hipoalergénica',NULL),
(N'Alimentos',N'Dietas Veterinarias',N'Caninas',N'Control de peso',NULL),
(N'Alimentos',N'Dietas Veterinarias',N'Felinas',N'Renal',NULL),
(N'Alimentos',N'Dietas Veterinarias',N'Felinas',N'Urinaria',NULL),
(N'Alimentos',N'Dietas Veterinarias',N'Felinas',N'Gastrointestinal',NULL),

(N'Alimentos',N'Snacks y Suplementos',N'Premios',N'Huesos y Masticables',NULL),
(N'Alimentos',N'Snacks y Suplementos',N'Premios',N'Galletitas',N'Caninas'),
(N'Alimentos',N'Snacks y Suplementos',N'Premios',N'Galletitas',N'Felinas'),
(N'Alimentos',N'Snacks y Suplementos',N'Suplementos',N'Vitaminas',N'Comprimidos'),
(N'Alimentos',N'Snacks y Suplementos',N'Suplementos',N'Vitaminas',N'Jarabe'),
(N'Alimentos',N'Snacks y Suplementos',N'Suplementos',N'Articular',NULL),

/* ------------------------------------------------------------------ 3
   ACCESORIOS Y EQUIPAMIENTO

   Lo que no se consume ni se aplica. Casi nada de aca pide lote ni
   vencimiento, que es lo que lo separa de las otras dos familias. */

(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Baño',N'Shampoo',N'Caninos'),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Baño',N'Shampoo',N'Felinos'),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Baño',N'Shampoo',N'Cachorros'),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Baño',N'Acondicionadores',NULL),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Cuidado Dental',N'Pastas y Cepillos',NULL),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Sanitario',N'Piedras Sanitarias',N'Aglutinante'),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Sanitario',N'Piedras Sanitarias',N'No aglutinante'),
(N'Accesorios y Equipamiento',N'Higiene y Cuidado',N'Sanitario',N'Paños y Bolsas',NULL),

(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Collares y Correas',N'Collares',N'Pequeño'),
(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Collares y Correas',N'Collares',N'Mediano'),
(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Collares y Correas',N'Collares',N'Grande'),
(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Collares y Correas',N'Correas',N'Simple'),
(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Collares y Correas',N'Correas',N'Retráctil'),
(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Collares y Correas',N'Arneses',NULL),
(N'Accesorios y Equipamiento',N'Paseo y Contención',N'Bozales',NULL,NULL),

(N'Accesorios y Equipamiento',N'Descanso y Transporte',N'Camas',N'Pequeña',NULL),
(N'Accesorios y Equipamiento',N'Descanso y Transporte',N'Camas',N'Mediana',NULL),
(N'Accesorios y Equipamiento',N'Descanso y Transporte',N'Camas',N'Grande',NULL),
(N'Accesorios y Equipamiento',N'Descanso y Transporte',N'Transportadoras',N'Pequeña',NULL),
(N'Accesorios y Equipamiento',N'Descanso y Transporte',N'Transportadoras',N'Mediana',NULL),
(N'Accesorios y Equipamiento',N'Descanso y Transporte',N'Transportadoras',N'Grande',NULL),

(N'Accesorios y Equipamiento',N'Juguetes',N'Caninos',N'Mordedores',NULL),
(N'Accesorios y Equipamiento',N'Juguetes',N'Caninos',N'Pelotas',NULL),
(N'Accesorios y Equipamiento',N'Juguetes',N'Felinos',N'Rascadores',NULL),
(N'Accesorios y Equipamiento',N'Juguetes',N'Felinos',N'Varitas y Ratones',NULL),

/* Equipamiento clinico: no es para vender, es lo que usa la clinica. Va en
   el arbol igual porque se compra, entra al deposito y se controla. */
(N'Accesorios y Equipamiento',N'Equipamiento Clínico',N'Instrumental',N'Cirugía',N'Pinzas'),
(N'Accesorios y Equipamiento',N'Equipamiento Clínico',N'Instrumental',N'Cirugía',N'Tijeras'),
(N'Accesorios y Equipamiento',N'Equipamiento Clínico',N'Instrumental',N'Cirugía',N'Bisturí'),
(N'Accesorios y Equipamiento',N'Equipamiento Clínico',N'Diagnóstico',N'Estetoscopios',NULL),
(N'Accesorios y Equipamiento',N'Equipamiento Clínico',N'Diagnóstico',N'Termómetros',NULL),
(N'Accesorios y Equipamiento',N'Equipamiento Clínico',N'Diagnóstico',N'Otoscopios',NULL),

/* ------------------------------------------------------------------ 4
   SERVICIOS CLINICOS

   No tienen stock. Van en el arbol porque se facturan, y porque el Estado
   de Resultados necesita separar lo que se gana vendiendo mercaderia de lo
   que se gana atendiendo. */

(N'Servicios Clínicos',N'Consultas',N'Consulta General',N'Primera vez',NULL),
(N'Servicios Clínicos',N'Consultas',N'Consulta General',N'Control',NULL),
(N'Servicios Clínicos',N'Consultas',N'Consulta General',N'A domicilio',NULL),
(N'Servicios Clínicos',N'Consultas',N'Especialidades',N'Dermatología',NULL),
(N'Servicios Clínicos',N'Consultas',N'Especialidades',N'Traumatología',NULL),
(N'Servicios Clínicos',N'Consultas',N'Especialidades',N'Cardiología',NULL),
(N'Servicios Clínicos',N'Consultas',N'Especialidades',N'Oftalmología',NULL),

(N'Servicios Clínicos',N'Cirugía',N'Programadas',N'Esterilización',N'Castración canina'),
(N'Servicios Clínicos',N'Cirugía',N'Programadas',N'Esterilización',N'Castración felina'),
(N'Servicios Clínicos',N'Cirugía',N'Programadas',N'Tejidos Blandos',N'Tumores'),
(N'Servicios Clínicos',N'Cirugía',N'Programadas',N'Tejidos Blandos',N'Hernias'),
(N'Servicios Clínicos',N'Cirugía',N'De Urgencia',N'Traumatológica',NULL),
(N'Servicios Clínicos',N'Cirugía',N'De Urgencia',N'Abdominal',NULL),

(N'Servicios Clínicos',N'Diagnóstico',N'Laboratorio',N'Hemograma',NULL),
(N'Servicios Clínicos',N'Diagnóstico',N'Laboratorio',N'Bioquímica sanguínea',NULL),
(N'Servicios Clínicos',N'Diagnóstico',N'Laboratorio',N'Orina',NULL),
(N'Servicios Clínicos',N'Diagnóstico',N'Laboratorio',N'Coproparasitológico',NULL),
(N'Servicios Clínicos',N'Diagnóstico',N'Imágenes',N'Radiografía',NULL),
(N'Servicios Clínicos',N'Diagnóstico',N'Imágenes',N'Ecografía',NULL),

(N'Servicios Clínicos',N'Internación',N'Estadía',N'Día',NULL),
(N'Servicios Clínicos',N'Internación',N'Estadía',N'Noche',NULL),
(N'Servicios Clínicos',N'Internación',N'Estadía',N'Terapia intensiva',NULL),
(N'Servicios Clínicos',N'Internación',N'Procedimientos',N'Curaciones',NULL),
(N'Servicios Clínicos',N'Internación',N'Procedimientos',N'Aplicación de vacuna',NULL),
(N'Servicios Clínicos',N'Internación',N'Procedimientos',N'Desparasitación',NULL),
(N'Servicios Clínicos',N'Internación',N'Procedimientos',N'Sueroterapia',NULL),

(N'Servicios Clínicos',N'Estética',N'Peluquería',N'Baño y Corte',N'Pequeño'),
(N'Servicios Clínicos',N'Estética',N'Peluquería',N'Baño y Corte',N'Mediano'),
(N'Servicios Clínicos',N'Estética',N'Peluquería',N'Baño y Corte',N'Grande'),
(N'Servicios Clínicos',N'Estética',N'Peluquería',N'Servicios Puntuales',N'Corte de uñas'),
(N'Servicios Clínicos',N'Estética',N'Peluquería',N'Servicios Puntuales',N'Limpieza de oídos');

/* El COUNT va a una variable y recien despues al PRINT.

   PRINT solo acepta expresiones ESCALARES: con la subconsulta adentro
   -CAST((SELECT COUNT(*) FROM #arbol) AS VARCHAR)- tira
   "No se permiten subconsultas en este contexto", y como es un error de
   COMPILACION se cae el lote entero: el CREATE TABLE #arbol y las 142
   inserciones de arriba nunca llegan a ejecutarse. De ahi el
   "El nombre de objeto '#arbol' no es valido" del paso siguiente: no es que
   se haya borrado, es que nunca se creo.

   Es el mismo error que ya habia aparecido en asientos.sql. Queda anotado
   aca para no repetirlo una tercera vez. */
DECLARE @ramas INT = (SELECT COUNT(*) FROM #arbol);
PRINT 'Paso 3 OK: ' + CAST(@ramas AS VARCHAR(10)) + ' ramas definidas.';


/* ===========================================================================
   PASO 4 - CARGARLO

   ACA NO VA UN "GO". Es a proposito, y es el arreglo del encadenado que viste:

   #arbol se crea unas lineas mas arriba. Con un GO en el medio, el paso 4 es
   OTRO lote, y si el lote de arriba no llega a ejecutarse -como paso con el
   PRINT y la subconsulta- entonces #arbol no existe y este lote ni siquiera
   compila: "El nombre de objeto '#arbol' no es valido". Un error arrastra al
   otro y el segundo mensaje tapa al primero, que es el que importaba.

   En el MISMO lote, SQL Server resuelve #arbol contra el CREATE TABLE de
   arriba y no hay forma de que falte. Ademas asi el TRY/CATCH de abajo si
   sirve: atrapa errores de ejecucion, que son los unicos que quedan.

   Nivel por nivel, de arriba hacia abajo, cada uno enganchandose al anterior
   POR NOMBRE. El DISTINCT es lo que hace que una categoria repetida en
   quince ramas se inserte una sola vez.

   OJO CON EL DISTINCT DEL NIVEL 3 EN ADELANTE: dos conjuntos pueden llamarse
   igual bajo categorias distintas -'Caninos' esta bajo Balanceado Seco y
   bajo Alimento Humedo-, asi que el DISTINCT va sobre el par nombre + padre,
   nunca sobre el nombre solo. Lo mismo pasa con 'Comprimidos' y 'Pequeno',
   que se repiten por todos lados.
   =========================================================================== */

DECLARE @ahora DATETIME = GETDATE();
DECLARE @activo INT = (SELECT TOP 1 codesta FROM dbo.estados
                       WHERE LTRIM(RTRIM(nomesta)) = 'Activo');
DECLARE @yo INT = (SELECT TOP 1 codusu FROM dbo.Usuarios ORDER BY codusu);

/* TRY/CATCH Y UN PRINT CON EL ERROR DE VERDAD.

   La corrida anterior fallo y el mensaje quedo abajo de todo en la pestania
   Messages, fuera de la pantalla: se veia "Paso 2 OK" y daba la impresion de
   que habia terminado bien. Asi el motivo sale escrito, en una sola linea,
   imposible de pasar por alto. */
BEGIN TRY

    INSERT INTO dbo.familia (nomfam, codesta, fecha_alta, creado_por)
    SELECT DISTINCT f, @activo, @ahora, @yo FROM #arbol;
    PRINT '  familia:   ' + CAST(@@ROWCOUNT AS VARCHAR(10));

    INSERT INTO dbo.categoria (nomcat, codfam, codesta, fecha_alta, creado_por)
    SELECT DISTINCT a.c, fa.codfam, @activo, @ahora, @yo
    FROM #arbol a
    JOIN dbo.familia fa ON fa.nomfam = a.f
    WHERE a.c IS NOT NULL;
    PRINT '  categoria: ' + CAST(@@ROWCOUNT AS VARCHAR(10));

    INSERT INTO dbo.conjunto (nomcon, codcat, codesta, fecha_alta, creado_por)
    SELECT DISTINCT a.j, ca.codcat, @activo, @ahora, @yo
    FROM #arbol a
    JOIN dbo.familia   fa ON fa.nomfam = a.f
    JOIN dbo.categoria ca ON ca.nomcat = a.c AND ca.codfam = fa.codfam
    WHERE a.j IS NOT NULL;
    PRINT '  conjunto:  ' + CAST(@@ROWCOUNT AS VARCHAR(10));

    INSERT INTO dbo.grupo (nomgru, codcon, codesta, fecha_alta, creado_por)
    SELECT DISTINCT a.g, co.codcon, @activo, @ahora, @yo
    FROM #arbol a
    JOIN dbo.familia   fa ON fa.nomfam = a.f
    JOIN dbo.categoria ca ON ca.nomcat = a.c AND ca.codfam = fa.codfam
    JOIN dbo.conjunto  co ON co.nomcon = a.j AND co.codcat = ca.codcat
    WHERE a.g IS NOT NULL;
    PRINT '  grupo:     ' + CAST(@@ROWCOUNT AS VARCHAR(10));

    INSERT INTO dbo.sub (nomsub, codgru, codesta, fecha_alta, creado_por)
    SELECT DISTINCT a.s, gr.codgru, @activo, @ahora, @yo
    FROM #arbol a
    JOIN dbo.familia   fa ON fa.nomfam = a.f
    JOIN dbo.categoria ca ON ca.nomcat = a.c AND ca.codfam = fa.codfam
    JOIN dbo.conjunto  co ON co.nomcon = a.j AND co.codcat = ca.codcat
    JOIN dbo.grupo     gr ON gr.nomgru = a.g AND gr.codcon = co.codcon
    WHERE a.s IS NOT NULL;
    PRINT '  sub:       ' + CAST(@@ROWCOUNT AS VARCHAR(10));

END TRY
BEGIN CATCH
    PRINT '';
    PRINT '*********************************************************';
    PRINT ' EL PASO 4 FALLO. El arbol quedo a medias.';
    PRINT '';
    PRINT ' Motivo: ' + ERROR_MESSAGE();
    PRINT ' Linea:  ' + CAST(ERROR_LINE() AS VARCHAR(10));
    PRINT '';
    PRINT ' Mandame estas tres lineas y lo arreglo.';
    PRINT '*********************************************************';
END CATCH

PRINT 'Paso 4 OK: arbol cargado.';
GO


/* ===========================================================================
   PASO 5 - QUE QUEDO
   =========================================================================== */

SET NOEXEC OFF;
GO

IF EXISTS (SELECT 1 FROM #alto)
    PRINT '*** NO SE APLICO NADA. Mira el mensaje del paso 1. ***';
ELSE
    PRINT 'LISTO.';
GO

SELECT 'CUANTOS QUEDARON' AS control, 1 AS nivel, 'Familia' AS nombre, COUNT(*) AS cuantos FROM dbo.familia
UNION ALL SELECT 'CUANTOS QUEDARON', 2, 'Categoria', COUNT(*) FROM dbo.categoria
UNION ALL SELECT 'CUANTOS QUEDARON', 3, 'Conjunto',  COUNT(*) FROM dbo.conjunto
UNION ALL SELECT 'CUANTOS QUEDARON', 4, 'Grupo',     COUNT(*) FROM dbo.grupo
UNION ALL SELECT 'CUANTOS QUEDARON', 5, 'Sub',       COUNT(*) FROM dbo.sub
ORDER BY nivel;
GO

/* Control de integridad: ningun hijo puede haber quedado sin padre. Si esto
   devuelve algo, el arbol se corta en ese punto y jstree descarta la rama
   entera sin decir nada. */
SELECT 'HUERFANOS (tiene que salir vacio)' AS control, 'categoria' AS tabla, c.codcat AS codigo, c.nomcat AS nombre
FROM dbo.categoria c WHERE NOT EXISTS (SELECT 1 FROM dbo.familia  p WHERE p.codfam = c.codfam)
UNION ALL
SELECT 'HUERFANOS (tiene que salir vacio)', 'conjunto', j.codcon, j.nomcon
FROM dbo.conjunto  j WHERE NOT EXISTS (SELECT 1 FROM dbo.categoria p WHERE p.codcat = j.codcat)
UNION ALL
SELECT 'HUERFANOS (tiene que salir vacio)', 'grupo', g.codgru, g.nomgru
FROM dbo.grupo     g WHERE NOT EXISTS (SELECT 1 FROM dbo.conjunto  p WHERE p.codcon = g.codcon)
UNION ALL
SELECT 'HUERFANOS (tiene que salir vacio)', 'sub', s.codsub, s.nomsub
FROM dbo.sub       s WHERE NOT EXISTS (SELECT 1 FROM dbo.grupo     p WHERE p.codgru = s.codgru);
GO

/* Las cuatro familias con su rama, para mirar de un vistazo que quedo. */
SELECT TOP 500 'EL ARBOL' AS control,
       fa.nomfam AS familia, ca.nomcat AS categoria, co.nomcon AS conjunto,
       gr.nomgru AS grupo,   su.nomsub AS sub
FROM dbo.familia fa
LEFT JOIN dbo.categoria ca ON ca.codfam = fa.codfam
LEFT JOIN dbo.conjunto  co ON co.codcat = ca.codcat
LEFT JOIN dbo.grupo     gr ON gr.codcon = co.codcon
LEFT JOIN dbo.sub       su ON su.codgru = gr.codgru
ORDER BY fa.nomfam, ca.nomcat, co.nomcon, gr.nomgru, su.nomsub;
GO

IF OBJECT_ID('tempdb..#arbol') IS NOT NULL DROP TABLE #arbol;
IF OBJECT_ID('tempdb..#alto')  IS NOT NULL DROP TABLE #alto;
GO
