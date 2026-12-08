/* ===========================================================================
   EL PROCEDIMIENTO QUE FALTA: LEER EL DESGLOSE DE UNA FACTURA

   Es un solo objeto. Va aparte porque el lote que lo creaba NUNCA LLEGO a tu
   maquina: base_fiscal_pantallas.sql quedo en disco con 4 lotes y 17.418
   bytes, cuando la version que yo arme tenia 5 lotes y 18.903. Es la segunda
   vez en esta sesion que un archivo se sube incompleto sin avisar.

   COMO SE NOTA EL PROBLEMA HOY: abris una factura de proveedor que SI tiene
   el desglose cargado y los cuatro campos aparecen VACIOS. El dato esta en la
   base -la factura 6 tiene gravado_10 = 1.000.000 e iva_10 = 100.000, y el
   libro de compras los muestra bien- pero la pantalla no los puede leer y
   contesta "No se pudo leer el desglose".

   PELIGRO CONCRETO mientras falte: si abris una factura desglosada y la
   guardas de nuevo, los cuatro campos salen vacios y el desglose SE BORRA.

   POR QUE UN PROCEDIMIENTO APARTE Y NO AGREGARLE COLUMNAS A
   buscar_factura_proveedor: ese devuelve CUATRO conjuntos de resultados
   -cabecera, recepciones, ordenes de compra y pagos- y hace un SELECT con
   las columnas nombradas una por una. Agregarle cuatro obliga a reescribirlo
   entero, y reescribir un procedimiento largo a partir de un volcado leido a
   medias es como se pierde una funcion en silencio. Son cuatro numeros: el
   viaje extra no se nota.
   =========================================================================== */

CREATE OR ALTER PROCEDURE dbo.buscar_desglose_factura_proveedor
    @codigo_factura INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT  f.codigo_factura,
            f.gravado_10, f.iva_10, f.gravado_5, f.iva_5,
            f.total, f.total_iva, f.total_exento,
            desglosado = CASE WHEN f.iva_10 IS NOT NULL OR f.iva_5 IS NOT NULL
                              THEN 1 ELSE 0 END
      FROM  dbo.Facturas_Proveedor f
     WHERE  f.codigo_factura = @codigo_factura;
END;
GO


/* ===========================================================================
   COMPROBAR. Los dos tienen que decir ok, y la segunda consulta tiene que
   devolver el desglose de la factura 6: gravado_10 1.000.000, iva_10 100.000.
   =========================================================================== */
SELECT  sp_leer    = CASE WHEN OBJECT_ID('dbo.buscar_desglose_factura_proveedor') IS NULL
                          THEN 'FALTA' ELSE 'ok' END,
        sp_guardar = CASE WHEN OBJECT_ID('dbo.GuardarDesgloseFacturaProveedor') IS NULL
                          THEN 'FALTA' ELSE 'ok' END;
GO

EXEC dbo.buscar_desglose_factura_proveedor @codigo_factura = 6;
GO
