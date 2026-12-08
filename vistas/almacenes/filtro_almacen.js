/* =========================================================================
   FILTRO DEL LISTADO DE ALMACENES
   -------------------------------------------------------------------------
   Todo el trabajo lo hace initFiltroTabla(), en ../Clases/Filtro.js. Aca solo
   van las urls propias del modulo.

   Antes este archivo tenia ~5,7 KB de miFuncion1/miFuncion2 copiados del
   resto de los modulos: la misma logica repetida once veces con las urls
   cambiadas. Al pasar a la clase, ALMACENES hereda gratis todo lo que se le fue
   agregando al filtro de Compras:

     - "Es uno de" y "No es uno de", con carga de varios valores
     - filtros por usuario, que no se pisan entre personas
     - "Fijar este filtro", que sobrevive a Borrar Filtro
     - el escapado que cerro la inyeccion SQL
     - aviso cuando el servidor no devuelve resultados validos, en vez de
       mostrar la lista completa como si estuviera filtrada

   Y ademas se corrige un numero equivocado: este archivo apuntaba a
   op=filtrar7 / op=borrar7, que son los de LOTES. Ese endpoint armaba los
   botones de cada fila con $row["Codigo_lote"], una clave que en una fila de
   almacenes no existe, asi que filtrar aca tiraba warning y devolvia botones
   rotos. El endpoint de almacenes es el 8.

   IMPORTANTE: Filtro.js debe cargarse ANTES que este archivo en index.php.
   ========================================================================= */

$(document).ready(function () {

    initFiltroTabla({

        /* El mismo endpoint que usa el listado: al borrar el filtro se vuelve
           exactamente a la lista de siempre. */
        urlListado: '../../controladores/almacen.php?op=listar',

        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar8',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar8'
    });

});
