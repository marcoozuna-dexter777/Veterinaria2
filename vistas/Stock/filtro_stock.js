/* Filtro del listado de STOCK: todo lo hace initFiltroTabla (../Clases/Filtro.js).
   filtrar13 / borrar13 son los endpoints genericos de dbo.campos. */
$(document).ready(function () {
    initFiltroTabla({
        urlListado: '../../controladores/stock.php?op=listar',
        urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
        urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
    });
});
