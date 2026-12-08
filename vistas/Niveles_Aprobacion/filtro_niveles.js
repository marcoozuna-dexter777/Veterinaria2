/* =========================================================================
   FILTRO DEL LISTADO DE NIVELES DE APROBACION

   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js. Aca solo
   van las urls del modulo. Filtro.js debe cargarse ANTES que este archivo.

   filtrar13 / borrar13 se reusan, igual que en Solicitud de Compra: no tienen
   nada del modulo adentro, la tabla y la columna viajan en el POST.
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({
        urlListado: '../../controladores/niveles.php?op=listar',
        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
    });

});
