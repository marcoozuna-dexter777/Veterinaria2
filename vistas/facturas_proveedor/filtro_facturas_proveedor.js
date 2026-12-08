/* =========================================================================
   FILTRO DEL LISTADO DE FACTURAS_PROVEEDOR

   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js. Aca solo
   van las urls propias del modulo.

   filtrar13 / borrar13 son los MISMOS endpoints genericos que usan Compras,
   Recepcion, Stock, Inventarios, Clientes, Mascotas y Ventas: no tienen nada
   del modulo adentro. La tabla y la columna viajan en el POST -las manda
   Filtro.js leyendo el name= de la tabla y el titulo de la columna-.

   IMPORTANTE: Filtro.js debe cargarse ANTES que este archivo en index.php.
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({
        urlListado: '../../controladores/facturas_proveedor.php?op=listar',
        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
    });

});
