/* =========================================================================
   FILTRO DEL LISTADO DE SOLICITUDES DE COMPRA
   -------------------------------------------------------------------------
   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js. Aca solo
   van las urls propias del modulo.

   IMPORTANTE: Filtro.js debe cargarse ANTES que este archivo en index.php.

   filtrar13 / borrar13 son los MISMOS endpoints que usa Compras, y se reusan
   a proposito: no tienen nada del modulo adentro. La tabla y la columna a
   filtrar viajan en el POST -las manda Filtro.js leyendo el name= de la tabla
   y el titulo de la columna-, asi que el par sirve para cualquier listado. No
   hacia falta agregar un filtrar14.
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({

        /* El mismo endpoint que usa CONFIG_LISTADO_SOLICITUDES en
           funciones_solicitudes.js: al borrar el filtro se vuelve exactamente
           al listado de siempre. */
        urlListado: '../../controladores/solicitudes.php?op=listar',

        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
    });

});
