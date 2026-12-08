//
//$(document).ready(function() {
//    // Evita que aparezcan los mensajes de error de DataTables
////    $.fn.dataTable.ext.errMode = 'none';
//
//    // Valor de la tabla a consultar; puede ser dinámico o fijo
//    var nomtab = 'USUARIOS'; // o puedes usar: prompt("Ingrese el nombre de la tabla:")
//
//    // Petición AJAX para obtener los encabezados
//    $.ajax({
//        url: "../../controladores/usuario.php?op=cabeceras",
//        type: "POST",
//        data: { nomtab: nomtab },
//        dataType: "json",
//        success: function(response) {
//            // Mapeamos la respuesta para crear el arreglo de columnas
//            // Usamos el campo "nomcampver" como título y también como key para la data
//            var columnas = response.map(function(campo) {
//                return {
//                    title: campo.nomcampver,
//                    data: campo.nomcampver
//                };
//            });
//
//            // Inicializamos la DataTable sobre el elemento con ID "tabla_datos"
//            // Se destruye cualquier instancia anterior para evitar problemas
//            $('#tabla_datos').DataTable({
//                "destroy": true,       // Destruye la tabla anterior antes de crear la nueva
//                "data": [],            // En este caso, no cargamos filas, solo encabezados
//                "columns": columnas,   // Asigna los encabezados dinámicos
//                "responsive": true,
//                "language": {
//                    "sProcessing": "Procesando...",
//                    "sLengthMenu": "Mostrar _MENU_ registros",
//                    "sZeroRecords": "No se encontraron resultados",
//                    "sEmptyTable": "Ningún dato disponible en esta tabla",
//                    "sInfo": "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
//                    "sInfoEmpty": "Mostrando registros del 0 al 0 de un total de 0 registros",
//                    "sInfoFiltered": "(filtrado de un total de _MAX_ registros)",
//                    "sLoadingRecords": "Cargando...",
//                     "ajax":{
//            url:"../../controladores/usuario.php?op=listar",
//            type:"post",
//        },
//                    "oPaginate": {
//                        "sFirst": "Primero",
//                        "sLast": "Último",
//                        "sNext": "Siguiente",
//                        "sPrevious": "Anterior"
//                    }
//                }
//            });
//        },
//        error: function(xhr, status, error) {
//            console.error("Error al obtener los encabezados: ", error);
//        }
//    });
//});

//$(document).ready(function() {
//    var nomtab = 'USUARIOS';
//
//    $.ajax({
//        url: "../../controladores/usuario.php?op=cabeceras",
//        type: "POST",
//        data: { nomtab: nomtab },
//        dataType: "json",
//        success: function(response) {
//            var columnas = response.map(function(campo) {
//                return { title: campo.nomcampver, data: campo.nomcampver };
//            });
//
//            // Agregamos las columnas fijas al final
//            columnas.push(
//                { title: "EDITAR", data: null, defaultContent: '<button class="btn btn-warning btn-sm">✏️</button>' },
//                { title: "ELIMINAR", data: null, defaultContent: '<button class="btn btn-danger btn-sm">🗑️</button>' },
//                { 
//                    title: "", 
//                    data: null, 
//                    defaultContent: `<div class="dropdown">
//                        <button class="btn btn-light btn-sm dropdown-toggle" type="button" data-bs-toggle="dropdown" aria-expanded="false"></button>
//                        <ul class="dropdown-menu dropdown-menu-light">
//                            <li><a class="dropdown-item" id="btn-insert" href="#">Insertar Campos</a></li>
//                        </ul>
//                    </div>` 
//                }
//            );
//
//            $('#tabla_datos').DataTable({
//                "destroy": true,
//                "data": [],
//                "columns": columnas,
//                "responsive": true,
//                buttons: [
//           'excelHtml5',
//            'csvHtml5',
//        ],
//           "ordering": false,
//        "searching": false, 
//                "language": {
//              "sProcessing":     "Procesando...",
//            "sLengthMenu":     "Mostrar _MENU_ registros",
//            "sZeroRecords":    "No se encontraron resultados",
//            "sEmptyTable":     "Ningún dato disponible en esta tabla",
//           "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
//            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
//            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
//            "sInfoPostFix":    "",
////            "sSearch":         "Buscar:",
//            "sUrl":            "",
//           "sInfoThousands":  ",",
//           "sLoadingRecords": "Cargando...",
//                    "oPaginate": {
//                        "sFirst": "Primero",
//                        "sLast": "Último",
//                        "sNext": "Siguiente",
//                        "sPrevious": "Anterior"
//                    }
//                }
//            });
//        },
//        error: function(xhr, status, error) {
//            console.error("Error al obtener los encabezados: ", error);
//        }
//    });
//});


$(document).ready(function() {
    var nomtab = 'USUARIOS';

    $.ajax({
        url: "../../controladores/usuario.php?op=cabeceras",
        type: "POST",
        data: { nomtab: nomtab },
        dataType: "json",
        success: function(response) {
            var columnas = response.map(function(campo) {
                return { title: campo.nomcampver, data: campo.nomcampver };
            });

            // Agregamos las columnas fijas al final
          columnas.push(
    { title: "Editar", data: null, defaultContent: '<button class="btn btn-warning btn-sm">✏️</button>', orderable: false },
    { title: "Eliminar", data: null, defaultContent: '<button class="btn btn-danger btn-sm">🗑️</button>', orderable: false },
    { 
        title: "Opciones",  
        data: null, 
        orderable: false, // Evita que se intente ordenar esta columna
        render: function(data, type, row) {
            return `<div class="dropdown">
                        <button class="btn btn-light btn-sm dropdown-toggle" type="button" data-bs-toggle="dropdown" aria-expanded="false">Opciones</button>
                        <ul class="dropdown-menu dropdown-menu-light">
                            <li><a class="dropdown-item" id="btn-insert" href="#">Insertar Campos</a></li>
                        </ul>
                    </div>`;
        }
    }
);

            // **Generamos los encabezados dinámicamente en el HTML**
            var thead = $("#tabla_datos thead");
            thead.empty(); // Limpiamos cualquier contenido previo
            var filaEncabezado = "<tr>";
            columnas.forEach(function(col) {
                filaEncabezado += `<th>${col.title}</th>`;
            });
            filaEncabezado += "</tr>";
            thead.append(filaEncabezado);

            // **Inicializamos la DataTable con las columnas generadas**
       var tabla= $('#tabla_datos').DataTable({
        
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
 
        "ordering": false,
        "searching": false, 
        
        buttons: [
            'copyHtml5',
            'excelHtml5',
            'csvHtml5',
        ],
        "ajax":{
            url:"../../controladores/usuario.php?op=listar",
            type:"post",
        },

        "destroy": true,
       "responsive": true,
       "bInfo":true,
        "iDisplayLength": 10,
        "order": [[ 0, "desc" ]],
       
        "language": {
            "sProcessing":     "Procesando...",
            "sLengthMenu":     "Mostrar _MENU_ registros",
            "sZeroRecords":    "No se encontraron resultados",
            "sEmptyTable":     "Ningún dato disponible en esta tabla",
           "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
            "sInfoPostFix":    "",
//            "sSearch":         "Buscar:",
            "sUrl":            "",
           "sInfoThousands":  ",",
           "sLoadingRecords": "Cargando...",
            "oPaginate": {
                "sFirst":    "Primero",
                "sLast":     "Último",
                "sNext":     "Siguiente",
                "sPrevious": "Anterior"
            },

        },
    });
        },
        error: function(xhr, status, error) {
            console.error("Error al obtener los encabezados: ", error);
        }
    });
});


$(document).ready(function(){
    /* TODO: Listar informacion en el datatable js */
 //$.fn.dataTable.ext.errMode = 'none';
   var tabla= $('#tabla_datos').DataTable({
        
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
 
        "ordering": false,
        "searching": false, 
        
        buttons: [
            'copyHtml5',
            'excelHtml5',
            'csvHtml5',
        ],
        "ajax":{
            url:"../../controladores/usuario.php?op=listar",
            type:"post",
        },

        "destroy": true,
       "responsive": true,
       "bInfo":true,
        "iDisplayLength": 10,
        "order": [[ 0, "desc" ]],
       
        "language": {
            "sProcessing":     "Procesando...",
            "sLengthMenu":     "Mostrar _MENU_ registros",
            "sZeroRecords":    "No se encontraron resultados",
            "sEmptyTable":     "Ningún dato disponible en esta tabla",
           "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
            "sInfoPostFix":    "",
//            "sSearch":         "Buscar:",
            "sUrl":            "",
           "sInfoThousands":  ",",
           "sLoadingRecords": "Cargando...",
            "oPaginate": {
                "sFirst":    "Primero",
                "sLast":     "Último",
                "sNext":     "Siguiente",
                "sPrevious": "Anterior"
            },

        },
    });
    });