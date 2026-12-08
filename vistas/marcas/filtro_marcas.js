/* =========================================================================
   FILTRO DEL LISTADO DE MARCAS
   -------------------------------------------------------------------------
   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js.
   Aca solo van las urls propias del modulo.

   Antes este archivo tenia 5,7 KB de miFuncion1/miFuncion2 copiados del
   resto de los modulos: la misma logica repetida once veces, con las urls
   cambiadas. Al pasar a la clase, Marcas hereda gratis todo lo que se le
   fue agregando al filtro de Compras:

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

        /* El mismo endpoint que usa CONFIG_LISTADO_MARCAS en
           funciones_marcas.js: al borrar el filtro se vuelve exactamente al
           listado de siempre. */
        urlListado: '../../controladores/marcas.php?op=listar',

        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar10',

        /* Vuelve a apuntar a borrar10, que es el unico que BORRA el filtro
           guardado. Lo habia cambiado por marcas.php?op=listar para arreglar
           el 5 contra 7 al apretar Borrar Filtro, y con eso el filtro nunca
           mas se borraba de la base: al reabrir la columna el modal volvia
           con el valor viejo.

           El 5 contra 7 se arregla donde correspondia, en Filtro.js: borra
           con borrar10 y despues recarga con urlListado. */
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar10'
    });

});
