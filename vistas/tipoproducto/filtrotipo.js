/* =========================================================================
   FILTRO DEL LISTADO DE TIPOS DE PRODUCTO
   -------------------------------------------------------------------------
   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js. Aca solo
   van las urls propias del modulo.

   Antes este archivo tenia ~5,7 KB de miFuncion1/miFuncion2 copiados del
   resto de los modulos: la misma logica repetida once veces con las urls
   cambiadas. Al pasar a la clase, TIPOS DE PRODUCTO hereda gratis todo lo que se le fue
   agregando al filtro de Compras:

     - "Es uno de" y "No es uno de", con carga de varios valores
     - filtros por usuario, que no se pisan entre personas
     - "Fijar este filtro", que sobrevive a Borrar Filtro
     - el escapado que cerro la inyeccion SQL
     - aviso cuando el servidor no devuelve resultados validos, en vez de
       mostrar la lista completa como si estuviera filtrada

   IMPORTANTE: Filtro.js debe cargarse ANTES que este archivo en index.php.
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({

        /* El mismo endpoint que usa el listado: al borrar el filtro se vuelve
           exactamente a la lista de siempre. */
        urlListado: '../../controladores/tipoproducto.php?op=listar',

        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar2',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar2'
    });

});
