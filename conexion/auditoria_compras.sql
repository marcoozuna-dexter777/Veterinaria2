/* =========================================================================
   AUDITORIA EN LA TABLA Compras
   -------------------------------------------------------------------------
   Ejecutar entero en SSMS sobre la base Veterinaria.
   Al final hay VERIFICACION y VUELTA ATRAS.

   Agrega los mismos cinco sellos que ya tiene Productos, con los mismos
   nombres, para que el sistema sea uno solo y no cinco criterios distintos:

       fecha_alta            cuando se creo
       codusu                quien la creo          (puede que ya exista)
       fecha_modificacion    cuando se toco por ultima vez
       usuario_modificacion  quien la toco
       fecha_baja            cuando se dio de baja

   Todo va con IF COL_LENGTH(...) IS NULL, asi que el script se puede correr
   dos veces sin romper nada y no pisa una columna que ya este.

   =========================================================================
   LO QUE ESTE SCRIPT HACE Y LO QUE NO
   =========================================================================
   HACE:  crea las columnas y deja que fecha_alta se complete sola en cada
          alta nueva, con un DEFAULT. Eso no depende de nadie.

   NO HACE: llenar quien crea y quien modifica. El codigo de usuario lo sabe
          la aplicacion, no la base: para SQL Server todas las conexiones son
          'veterinaria_app'. Ese sellado tiene que hacerlo
          GuardarActualizarCompra, que ya recibe @UsuarioID como primer
          parametro. Abajo esta el bloque exacto para pegar; son cuatro
          lineas. Si me pasas el procedimiento te lo devuelvo ya modificado.

   =========================================================================
   LAS FILAS QUE YA EXISTEN QUEDAN CON LOS SELLOS VACIOS
   =========================================================================
   A proposito. No hay forma de saber cuando ni quien creo las 16 compras que
   ya estan cargadas. Se podria copiar la fecha de la compra a fecha_alta,
   pero eso seria inventar: la fecha de la compra es un dato del negocio -el
   dia de la operacion- y fecha_alta es cuando alguien la cargo al sistema.
   No son lo mismo y confundirlas arruina justamente para lo que sirve una
   auditoria. Un campo vacio dice "no se sabe", que es la verdad.
   ========================================================================= */

USE [Veterinaria];
GO


/* -------------------------------------------------------------------------
   1. Cuando se creo

   Con DEFAULT GETDATE(): toda compra nueva queda sellada sola, sin tocar el
   procedimiento. Es el unico de los cinco que la base puede resolver por su
   cuenta.

   NULL permitido para no tener que inventar un valor en las filas viejas.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Compras', 'fecha_alta') IS NULL
    ALTER TABLE dbo.Compras
        ADD fecha_alta DATETIME NULL CONSTRAINT DF_Compras_fecha_alta DEFAULT (GETDATE());
GO


/* -------------------------------------------------------------------------
   2. Quien la creo

   Puede que ya exista: buscar_comp devuelve nomusu, asi que hay un usuario
   asociado a la compra en algun lado. Si la columna ya esta, este bloque no
   hace nada y se sigue usando la que hay.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Compras', 'codusu') IS NULL
    ALTER TABLE dbo.Compras ADD codusu INT NULL;
GO


/* -------------------------------------------------------------------------
   3. y 4. Cuando y quien la modifico por ultima vez

   Sin DEFAULT: una compra recien creada NO esta modificada. Poner GETDATE()
   aca haria que fecha_alta y fecha_modificacion salieran siempre iguales, y
   entonces "ultima modificacion" no distinguiria una compra intacta de una
   que se edito diez veces.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Compras', 'fecha_modificacion') IS NULL
    ALTER TABLE dbo.Compras ADD fecha_modificacion DATETIME NULL;
GO

IF COL_LENGTH('dbo.Compras', 'usuario_modificacion') IS NULL
    ALTER TABLE dbo.Compras ADD usuario_modificacion INT NULL;
GO


/* -------------------------------------------------------------------------
   5. Cuando se dio de baja

   Se llena el dia que se implemente la baja logica. Hoy el sistema borra de
   verdad; la columna queda lista para cuando eso cambie, que es lo que
   corresponde en una tabla con plata: una compra borrada deberia poder
   mirarse, no desaparecer.
   ------------------------------------------------------------------------- */
IF COL_LENGTH('dbo.Compras', 'fecha_baja') IS NULL
    ALTER TABLE dbo.Compras ADD fecha_baja DATETIME NULL;
GO


/* =========================================================================
   LO QUE FALTA: EL SELLADO EN GuardarActualizarCompra

   Abri el procedimiento en SSMS. Ya recibe @UsuarioID como primer parametro,
   asi que no hay que cambiar la firma ni tocar el PHP.

   --- En la rama que hace INSERT, agregale a la lista de columnas y valores:

           codusu, fecha_alta
           ...
           @UsuarioID, GETDATE()

       (fecha_alta se llenaria sola por el DEFAULT, pero ponerla explicita
        deja el procedimiento diciendo lo que hace en vez de depender de algo
        declarado en otro lado.)

   --- En la rama que hace UPDATE, agregale al SET:

           usuario_modificacion = @UsuarioID,
           fecha_modificacion   = GETDATE()

   Nada mas. Y OJO con una cosa: el UPDATE NO tiene que tocar codusu ni
   fecha_alta. Quien creo la compra no cambia porque otro la edite; si el
   update los pisa, la auditoria pasa a decir que la creo el ultimo que la
   toco, que es exactamente lo contrario de lo que se busca.

   Si preferis, pegame el procedimiento como hiciste con los del filtro y te
   lo devuelvo modificado y probado.
   ========================================================================= */


/* =========================================================================
   VERIFICACION
   ========================================================================= */

SELECT 'columnas de auditoria' AS control,
       COLUMN_NAME, DATA_TYPE, IS_NULLABLE, COLUMN_DEFAULT
FROM   INFORMATION_SCHEMA.COLUMNS
WHERE  TABLE_NAME = 'Compras'
  AND  COLUMN_NAME IN ('fecha_alta','codusu','fecha_modificacion','usuario_modificacion','fecha_baja')
ORDER  BY COLUMN_NAME;

/* Como quedaron las compras que ya existian: fecha_alta en NULL es lo
   esperado, no un error. */
SELECT 'compras sin sello de alta' AS control, COUNT(*) AS cuantas
FROM   dbo.Compras WHERE fecha_alta IS NULL;

/* Despues de tocar el procedimiento, guarda una compra nueva y corre esto:
   fecha_alta y codusu tienen que venir llenos, y los de modificacion NULL.

SELECT TOP 5 codigo_compras, fecha_alta, codusu, fecha_modificacion, usuario_modificacion
FROM   dbo.Compras
ORDER  BY codigo_compras DESC;
*/


/* =========================================================================
   VUELTA ATRAS
   =========================================================================
ALTER TABLE dbo.Compras DROP CONSTRAINT DF_Compras_fecha_alta;
ALTER TABLE dbo.Compras DROP COLUMN fecha_alta, fecha_modificacion, usuario_modificacion, fecha_baja;
-- codusu NO se borra aca a proposito: si ya existia antes de este script,
-- borrarla se lleva puesto un dato que el sistema ya estaba usando.
   ========================================================================= */
