/* =========================================================================
   FILTRO DEL LISTADO DE COMPRAS
   -------------------------------------------------------------------------
   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js.
   Aca solo van las urls propias del modulo.

   IMPORTANTE: Filtro.js debe cargarse ANTES que este archivo en index.php.

   Para copiar el filtro a otro modulo alcanza con cambiar las tres urls por
   las que le correspondan, por ejemplo:

       initFiltroTabla({
           urlListado: '../../compartidos/funciones2.php?op=listar_almacen',
           urlFiltrar: '../../compartidos/funciones2.php?op=filtrar7',
           urlBorrar:  '../../compartidos/funciones2.php?op=borrar7'
       });
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({

        /* El mismo endpoint que usa CONFIG_LISTADO_COMPRAS en
           funciones_compras.js: al borrar el filtro se vuelve exactamente
           al listado de siempre. */
        urlListado: '../../controladores/compras.php?op=listar',

        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
    });

});
