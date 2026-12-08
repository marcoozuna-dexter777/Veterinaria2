/* =========================================================================
   EL FILTRO DE LA GRILLA DE EMPLEADOS

   El modal del filtro lo trae vistas/html/filtro_tabla.php y se abre
   tocando la cabecera de una columna. Pero ese include SOLO muestra el
   modal: quien tiene que hacer algo con lo elegido es el modulo. En
   Empleados no habia nadie escuchando, asi que "Aplicar Filtro" cerraba el
   modal y la grilla quedaba igual. Esto es lo que faltaba.

   OJO CON LO QUE HACE: no filtra la tabla que ya existe, la REARMA ENTERA
   apuntando al endpoint generico del filtro. Al rearmarla DataTables tira
   el contenedor .dt-buttons con el menu "Opciones" adentro, y tambien la
   configuracion de columnas. Por eso las dos funciones repiten dos cosas:

     - `buttons: BOTONES_FILTRO_EMP`, la MISMA lista escondida que usa
       funciones_empleados.js, mas `barraDeOpciones()` en initComplete, para
       que el menu vuelva a su lugar;
     - el `columnDefs` del enlace sobre el CODIGO, o despues de filtrar las
       filas dejarian de abrirse.

   La tabla y el campo salen del DOM -el atributo `name` de #tabla_datos y
   el texto de #campos-, igual que en los demas modulos. El endpoint, en
   cambio, es el del PROPIO modulo (controladores/empleados.php?op=filtrar)
   y no el generico de compartidos/funciones2.php: ese le pega a cada fila
   dos botones armados con un codusu que los empleados no tienen, y los
   Warning de PHP que salen antes del JSON lo dejan sin parsear -la grilla
   se queda en "Cargando..." sin decir por que-.

   Se carga DESPUES de funciones_empleados.js, y a proposito no destruye la
   tabla al cargarse: la grilla ya esta armada y andando.
   ========================================================================= */

var BOTONES_FILTRO_EMP = (typeof BOTONES_EXPORTAR_EMPLEADOS !== 'undefined')
    ? BOTONES_EXPORTAR_EMPLEADOS
    : [];

/* El enlace que abre el empleado va sobre el codigo, la columna 0. Es el
   mismo render que usa funciones_empleados.js. */
var COLUMNAS_EMP_FILTRO = [{
    targets: 0,
    render: function (data, type) {
        if (type !== 'display') { return data; }
        var cod = (data === null || data === undefined) ? '' : String(data);
        var div = document.createElement('div');
        div.textContent = cod;
        return '<a href="#" class="abrir-registro" data-id="'
             + cod.replace(/&/g, '&amp;').replace(/"/g, '&quot;') + '">'
             + div.innerHTML + '</a>';
    }
}];

var IDIOMA_EMP_FILTRO = {
    "sProcessing":     "Procesando...",
    "sLengthMenu":     "Mostrar _MENU_ registros",
    "sZeroRecords":    "No se encontraron resultados",
    "sEmptyTable":     "Ningún dato disponible en esta tabla",
    "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
    "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
    "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
    "sInfoPostFix":    "",
    "sSearch":         "Buscar:",
    "sUrl":            "",
    "sInfoThousands":  ",",
    "sLoadingRecords": "Cargando...",
    "oPaginate": {
        "sFirst": "Primero", "sLast": "Último",
        "sNext": "Siguiente", "sPrevious": "Anterior"
    }
};

function rearmarGrillaEmpleados(url, datos) {
    $('#tabla_datos').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
        "ordering": false,
        "searching": false,
        buttons: BOTONES_FILTRO_EMP,
        "columnDefs": COLUMNAS_EMP_FILTRO,
        "initComplete": function () {
            if (typeof barraDeOpciones === 'function') { barraDeOpciones(); }
        },
        "ajax": {
            url: url,
            type: "post",
            data: datos,
            /* Sin esto, un filtro que falla deja la grilla vacia y parece
               que no hay empleados que cumplan la condicion. */
            error: function (xhr) {
                var texto = xhr.status === 401
                    ? "Tu sesión expiró. Volvé a entrar."
                    : "No se pudo aplicar el filtro.";
                if (typeof swal !== 'undefined') {
                    swal.fire({ title: "Empleados", text: texto, icon: 'error' });
                }
            }
        },
        "bDestroy": true,
        "scrollX": true,
        "responsive": false,
        "bInfo": true,
        "iDisplayLength": 10,
        "order": [[0, "desc"]],
        "language": IDIOMA_EMP_FILTRO
    });
}

/* Aplicar Filtro */
function filtrarEmpleados(e) {
    if (e) { e.preventDefault(); }

    var select = document.getElementById('filtro');
    if (!select) { return; }

    var filtro = select.value;
    var tipo   = select.options[select.selectedIndex].text;
    var valor  = (document.getElementById('inputId')  || {}).value || '';
    var valor2 = (document.getElementById('inputId2') || {}).value || '';

    var orden = "asc";
    var radios = document.getElementsByName('mema');
    for (var i = 0; i < radios.length; i++) {
        if (radios[i].checked) { orden = radios[i].value; break; }
    }

    var tabla = document.getElementById('tabla_datos').getAttribute('name');
    var campo = (document.getElementById('campos') || {}).textContent || '';

    rearmarGrillaEmpleados(URL_EMPLEADOS + "?op=filtrar", {
        tabla: tabla,
        nombrecampos: campo,
        filtro: filtro,
        valor: valor,
        valor2: valor2,
        orden: orden,
        tipo: tipo,
        fijado: (document.getElementById('fijarFiltro') || {}).checked ? 1 : 0
    });
}

/* Borrar Filtro: borra el filtro guardado de este usuario y vuelve a traer
   el listado completo. */
function borrarFiltroEmpleados() {
    var tabla = document.getElementById('tabla_datos').getAttribute('name');
    var campo = (document.getElementById('campos') || {}).textContent || '';
    rearmarGrillaEmpleados(URL_EMPLEADOS + "?op=borrar_filtro", {
        tabla: tabla,
        nombrecampos: campo
    });
}

$(document).ready(function () {
    $("#filtro_form1").on("submit", filtrarEmpleados);
    $("#filtro_form1").on("reset",  function () { borrarFiltroEmpleados(); });
});
