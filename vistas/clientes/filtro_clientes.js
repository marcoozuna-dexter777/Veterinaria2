/* =========================================================================
   FILTRO DEL LISTADO DE CLIENTES

   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js. Aca solo
   van las urls propias del modulo.

   filtrar13 / borrar13 son los MISMOS endpoints genericos que usan Compras,
   Solicitud de Compra, Recepcion, Stock e Inventarios: no tienen nada del
   modulo adentro. La tabla y la columna viajan en el POST -las manda
   Filtro.js leyendo el name= de la tabla y el titulo de la columna-, asi que
   el par sirve para cualquier listado que salga de dbo.campos.

   IMPORTANTE: Filtro.js debe cargarse ANTES que este archivo en index.php.
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({
        urlListado: '../../controladores/clientes.php?op=listar',
        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
    });

});
