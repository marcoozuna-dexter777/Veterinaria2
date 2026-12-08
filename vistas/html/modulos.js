if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

/* Verdadero cuando se toco al menos un campo desde que se abrio el panel.
   La pantalla se rearma al CERRAR, no en cada clic: ver mas abajo. */
var hayCamposCambiados = false;

/* off + on: filtro_modulos.php carga este archivo y el index del modulo lo
   vuelve a cargar, asi que sin el off los handlers quedan registrados dos
   veces y cada clic abre el panel y pide la lista dos veces. */
$(document).off("click.campos").on("click.campos", "#btn-insert", function(){
var tablas = document.getElementById('tabla_datos');
var tabla = tablas.getAttribute('name');
hayCamposCambiados = false;
$('#modalpermiso').modal('show');
    /* TODO: Listar informacion en el datatable js */
$('#permisos_data').DataTable({
    processing: true,
    serverSide: false,
    paging: false,
    ordering: false,
    scrollY: "500px",
    scrollCollapse: true,
    info: false,
    dom: 'Bfrtip',
    /* 'B' en el dom crea la barra de botones, y SIN esta lista la extension
       pone los que el tema trae por defecto: Copy, Excel, CSV, PDF y Print.
       Aca alcanza con Excel y CSV -es la configuracion de las columnas de
       una grilla, no un informe-, asi que la lista va explicita. */
    buttons: [
        { extend: 'excelHtml5', title: 'Campos' },
        { extend: 'csvHtml5',   title: 'Campos' }
    ],
    ajax: {
        url: "../../compartidos/funciones2.php?op=modulos",
        type: "post",
        data: { tabla: tabla },
        dataSrc: "aaData"   // 🔥 ESTA ES LA CLAVE
    },
    destroy: true,
    responsive: true
});

});









/* =========================================================================
   MOSTRAR U OCULTAR UNA COLUMNA DE LA GRILLA

   COMO ESTABA, Y POR QUE NO SE VEIA EL CAMBIO

       function habilitar(codcamp){
           $.post(".../?op=habilitar", {codcamp:codcamp}, function(data){
               $('#permisos_data').DataTable().ajax.reload();
               $('#tabla_datos').DataTable().ajax.reload();
           });
           document.getElementById("modalpermiso")
                   .addEventListener("shown.bs.modal", function () { ... });
       }

   Cuatro cosas:

   1. NO MIRABA LA RESPUESTA. El callback de $.post corre igual haya salido
      bien o mal; y del otro lado el endpoint no imprimia nada, asi que no
      habia nada que mirar. Peor: el metodo del modelo tiraba un fatal de PHP
      -hacia fetchAll() sobre un UPDATE- que llegaba como HTML y se ignoraba.
      El campo SI se cambiaba en la base, pero la pantalla no se enteraba.

   2. RECARGABA SOLO LOS DATOS, NO LAS COLUMNAS. ajax.reload() vuelve a pedir
      las FILAS, pero el <thead> lo arma PHP cuando carga la pagina. Activar
      una columna cambia cuantas celdas manda el servidor, y el encabezado
      seguia teniendo las de antes: mas celdas que columnas es
      "Requested unknown parameter", y menos deja la ultima vacia.

   3. AGREGABA UN LISTENER NUEVO EN CADA CLIC. addEventListener sobre el mismo
      elemento y el mismo evento, una vez por cada vez que se toca un boton.
      Despues de diez clics hay diez copias del mismo handler.

   4. Aparte, el boton llamaba tambien a actualizarContenido(), que pedia
      cabeceras.php y moria con otro fatal. Eso ya se saco del boton.

   AHORA: se mira la respuesta, y si el cambio se aplico SE RECARGA LA PAGINA.

   Recargar es lo que corresponde y es lo que pediste: el <thead>, la grilla,
   el filtro y el formulario se rearman todos desde PHP con la configuracion
   nueva, en vez de ir parchando cada uno a mano y que alguno quede
   desincronizado. Es una sola vez, al tocar el boton.
   ========================================================================= */
function cambiarCampo(codcamp, operacion) {

    $.ajax({
        url: '../../compartidos/funciones2.php?op=' + operacion,
        type: 'post',
        data: { codcamp: codcamp },
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            var msg = (data && data.error) ? data.error : 'No se pudo cambiar el campo.';
            console.error('[Campos] ' + operacion + ' ' + codcamp + ': ' + msg);
            if (typeof Swal !== 'undefined') {
                Swal.fire({ title: 'Campos Visibles', text: msg, icon: 'error' });
            }
            return;
        }

        /* NO se recarga la pantalla aca.

           Antes cada clic recargaba la pagina, y eso cerraba el panel: para
           agregar o sacar tres campos habia que abrirlo tres veces. Ahora el
           cambio se guarda en la base -eso ya paso, arriba-, se vuelve a
           pedir la lista para que el boton de esa fila cambie de SI a NO, y
           la pantalla se rearma UNA sola vez cuando cerras el panel.

           La recarga sigue siendo necesaria: el <thead> de la grilla lo arma
           PHP al cargar la pagina, asi que agregar una columna cambia cuantas
           celdas manda el servidor y el encabezado tiene que volver a salir
           de la misma configuracion. */
        hayCamposCambiados = true;
        if ($.fn.DataTable.isDataTable('#permisos_data')) {
            $('#permisos_data').DataTable().ajax.reload(null, false);
        }
    })
    .fail(function (xhr) {
        var msg = 'No se pudo cambiar el campo.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { /* no era JSON */ }
        console.error('[Campos] ' + operacion + ' ' + codcamp + ' fallo: HTTP ' + xhr.status);
        if (typeof Swal !== 'undefined') {
            Swal.fire({ title: 'Campos Visibles', text: msg, icon: 'error' });
        }
    });
}

/* Los dos nombres de siempre: los botones del panel los llaman por onClick,
   y ese HTML lo arma el servidor en funciones2.php?op=modulos. */
function habilitar(codcamp)   { cambiarCampo(codcamp, 'habilitar'); }
function deshabilitar(codcamp){ cambiarCampo(codcamp, 'deshabilitar'); }

/* Al cerrar el panel, si se toco algo, recien ahi se rearma la pantalla.

   'hidden' y no 'hide': se espera a que el modal termine de cerrarse, si no
   la recarga corta la animacion y queda el fondo gris pegado un instante.
   Vale tanto para el boton Cerrar como para la X y para el Escape. */
$(document).off("hidden.bs.modal.campos").on("hidden.bs.modal.campos", "#modalpermiso", function () {
    if (!hayCamposCambiados) { return; }
    hayCamposCambiados = false;
    window.location.reload();
});


/* El aria-hidden del modal: se registraba de nuevo en CADA clic de los
   botones de arriba. Va una sola vez, al cargar. */
$(function () {
    var modal = document.getElementById('modalpermiso');
    if (modal) {
        modal.addEventListener('shown.bs.modal', function () {
            this.removeAttribute('aria-hidden');
        });
    }
});

function actualizar(){

        $('#tabla_datos').DataTable().ajax.reload();

}


//async function generarTablaHTML(param) {
//    try {
//        // Llamar a una API que obtenga los datos de SQL Server
//        let response = await fetch(`/html/obtener_campos.php?param=${param}`);
//        let data = await response.json();
//
//        // Verificar si la respuesta contiene datos
//        if (!data || data.length === 0) {
//            console.error("No se encontraron datos.");
//            return;
//        }
//
//        // Crear tabla
//        let tabla = document.createElement("table");
//        tabla.id = "tabla_datos";
//        tabla.name = param;
//
//        // Crear encabezado de la tabla
//        let thead = document.createElement("thead");
//        let trHead = document.createElement("tr");
//
//        // Agregar cabeceras dinámicas
//        data.forEach(row => {
//            let th = document.createElement("th");
//            th.textContent = row.nomcampver;
//            trHead.appendChild(th);
//        });
//
//        // Agregar columnas adicionales: Editar y Eliminar
//        let editarTh = document.createElement("th");
//        editarTh.textContent = "Editar";
//        trHead.appendChild(editarTh);
//
//        let eliminarTh = document.createElement("th");
//        eliminarTh.textContent = "Eliminar";
//        trHead.appendChild(eliminarTh);
//
//        // Agregar el botón de menú
//        let menuTh = document.createElement("th");
//        menuTh.innerHTML = `
//            <div class="dropdown">
//                <button class="btn btn-light btn-sm dropdown-toggle" type="button">
//                </button>
//                <ul class="dropdown-menu dropdown-menu-light">
//                    <li><a class="dropdown-item" id="btn-insert" href="#">Insertar Campos</a></li>
//                </ul>
//            </div>
//        `;
//        trHead.appendChild(menuTh);
//
//        thead.appendChild(trHead);
//        tabla.appendChild(thead);
//
//        // Agregar la tabla al cuerpo de la página
//        document.body.appendChild(tabla);
//    } catch (error) {
//        console.error("Error al generar la tabla:", error);
//    }
//}

// Llamar a la función con el parámetro deseado













//function actualizarTabla(tabla) {
//    // Enviar una solicitud AJAX al backend para regenerar la tabla
//    $.ajax({
//        url: "../../compartidos/funciones2.php?op=modulos", // Cambia esto por la URL de tu archivo PHP
//        method: "POST",
//        data: { tabla: tabla }, // Cambia "USUARIOS" por la tabla que desees
//        dataType: "json",
//        success: function (response) {
//            // Actualizar el contenedor de la tabla con la nueva tabla generada
//            $('#contenedorTabla').html(response.tablaHTML);
//        },
//        error: function (xhr, status, error) {
//            console.error("Error al actualizar la tabla:", error);
//        }
//    });
//}


 




//function eliminarEncabezadoDeTabla( textoEncabezado) {
//    // Obtener la tabla por su ID
//    var tabla = document.getElementById("tabla_datos");
//
//    // Obtener todos los elementos <th> de la tabla
//    var ths = tabla.getElementsByTagName("th");
//
//    // Recorrer los elementos <th>
//    for (var i = 0; i < ths.length; i++) {
//        // Si el texto del encabezado coincide con el parámetro, eliminar el encabezado
//        if (ths[i].innerText === textoEncabezado) {
//            ths[i].parentNode.removeChild(ths[i]);
//            break; // Salir del bucle una vez que se encuentre y elimine el encabezado
//        }
//    }
//}







    // Función para agregar una nueva columna
//    function agregarColumna(nuevoEncabezado) {
//         var table = $('#tabla_datos').DataTable();
//        // Añadir el encabezado al final
//        $('#tabla_datos thead tr').append('<th>' + nuevoEncabezado + '</th>');
//
//        // Añadir una nueva columna a cada fila de datos
//        table.rows().every(function() {
//            this.node().insertCell(-1); // -1 añade al final
//        });
//
//        // Redibujar la tabla para que se vea el cambio
//        table.draw();
//    }




//function borrarColumnasExceptoDosUltimas() {
//    var tablas = document.getElementsByTagName("#tabla_datos");
//    
//    for (var t = 0; t < tablas.length; t++) {
//        var filas = tablas[t].getElementsByTagName("tr");
//
//        for (var i = 0; i < filas.length; i++) {
//            var celdas = filas[i].getElementsByTagName("td");
//            var encabezados = filas[i].getElementsByTagName("th");
//            var numColumnas = celdas.length > encabezados.length ? celdas.length : encabezados.length;
//
//            // Borrar todas las celdas/encabezados excepto las dos últimas
//            for (var j = numColumnas - 3; j >= 0; j--) {
//                if (celdas[j]) {
//                    filas[i].removeChild(celdas[j]);
//                } else if (encabezados[j]) {
//                    filas[i].removeChild(encabezados[j]);
//                }
//            }
//        }
//    }
//}

//
//function agregarColumna(nuevoEncabezado, posicion) {
//    var table = $('#tabla_datos').DataTable();
//
//    // Añadir el encabezado en la posición específica
//    var headerCells = $('#tabla_datos thead tr th');
//    if (posicion >= 0 && posicion <= headerCells.length) {
//        $('<th>' + nuevoEncabezado + '</th>').insertBefore(headerCells.eq(posicion));
//    } else {
//        console.error("Posición fuera de rango.");
//        return;
//    }
//
//    // Añadir una nueva columna a cada fila de datos en la posición específica
//    table.rows().every(function() {
//        var cell = this.node().insertCell(posicion);
//        cell.innerHTML = ''; // Puedes ajustar el contenido inicial de la celda aquí
//    });
//
//    // Redibujar la tabla para que se vea el cambio
//    table.columns.adjust().draw();
//}
//function agregarColumna(nuevoEncabezado, posicion) {
//    var table = $('#tabla_datos').DataTable();
//
//    // Validar posición
//    var headerCells = $('#tabla_datos thead tr th');
//    if (posicion < 0 || posicion > headerCells.length) {
//        console.error("Posición fuera de rango.");
//        return;
//    }
//
//    // Agregar un encabezado al DOM en la posición específica
//    var headerRow = $('#tabla_datos thead tr');
//    var newHeader = $('<th>' + nuevoEncabezado + '</th>');
//    if (posicion < headerCells.length) {
//        newHeader.insertBefore(headerCells.eq(posicion));
//    } else {
//        headerRow.append(newHeader); // Agregar al final si es la última posición
//    }
//
//    // Agregar una nueva columna vacía a cada fila
//    table.rows().every(function(rowIdx) {
//        var row = this.node();
//        var newCell = document.createElement('td');
//        newCell.innerHTML = ''; // Contenido inicial de la celda
//        var cells = $(row).find('td');
//        if (posicion < cells.length) {
//            $(newCell).insertBefore(cells.eq(posicion));
//        } else {
//            $(row).append(newCell); // Agregar al final si es la última posición
//        }
//    });
//
//    // Redibujar la tabla para reflejar los cambios
//    table.columns.adjust().draw();
//}




//function listar(tabla)
//{
//  $(document).ready(function(){
//    /* TODO: Listar informacion en el datatable js */
//    $('#tabla_datos').DataTable({
//        "aProcessing": true,
//        "aServerSide": true,
//        dom: 'Bfrtip',
//         "ordering": false,
//          "searching": false, 
//        buttons: [
//            'copiarHtml5',
//            'excelHtml5',
//            'csvHtml5',
//        ],
//        "ajax":{
//            url:"../../compartidos/funciones2.php?op=listarusuarios",
//            type:"post",
//           data:{tabla:tabla}
//   
//        },
//        
//        "bDestroy": true,
//        "responsive": true,
//        "bInfo":true,
//        "iDisplayLength": 10,
//        "order": [[ 0, "desc" ]],
//        "language": {
//            "sProcessing":     "Procesando...",
//            "sLengthMenu":     "Mostrar _MENU_ registros",
//            "sZeroRecords":    "No se encontraron resultados",
//            "sEmptyTable":     "Ningún dato disponible en esta tabla",
//            "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
//            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
//            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
//            "sInfoPostFix":    "",
//            "sSearch":         "Buscar:",
//            "sUrl":            "",
//            "sInfoThousands":  ",",
//            "sLoadingRecords": "Cargando...",
//            "oPaginate": {
//                "sFirst":    "Primero",
//                "sLast":     "Último",
//                "sNext":     "Siguiente",
//                "sPrevious": "Anterior"
//            },
//
//        },
//    });
// 
//
//
//
//
//   
//    
//    });
//
//}
// function ocultar_mostrar(valor,posi)
//{   
//$('#miTabla').DataTable().column(posi).visible(valor);
//}








