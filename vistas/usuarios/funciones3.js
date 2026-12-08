/* =========================================================================
   EL FILTRO DE LA GRILLA

   OJO CON LO QUE HACE ESTE ARCHIVO: no filtra la tabla que ya existe, la
   REARMA ENTERA. Las dos funciones de abajo llaman otra vez a
   $('#tabla_datos').DataTable({...}), con su propia configuracion y
   apuntando a otro endpoint.

   Eso tiene una consecuencia que costo encontrar: al rearmarla, DataTables
   tira el contenedor .dt-buttons y lo vuelve a crear desde la configuracion
   de ACA. Los tres botones sueltos -Copiar, Excel, CSV- que estaban escritos
   en estas dos funciones volvian a aparecer, y el menu "Opciones" con
   Insertar Campos y Exportar a desaparecia.

   El sintoma era enganoso: la pantalla arrancaba bien y se rompia recien
   despues de tocar el filtro, asi que mirandola recien cargada parecia
   estar arreglada.

   Ahora las dos usan la MISMA lista de botones que funcciones_usuario.js
   -escondidos, se disparan desde el menu- y el menu se vuelve a armar solo,
   porque funcciones_usuario.js escucha el evento `init.dt`.

   La variable puede no existir si este archivo se carga sin el otro; en ese
   caso queda sin botones, que es mejor que romper la grilla entera.
   ========================================================================= */

var BOTONES_FILTRO = (typeof BOTONES_EXPORTAR_USUARIOS !== 'undefined')
    ? BOTONES_EXPORTAR_USUARIOS
    : [];

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}


function miFuncion1(e) {
        e.preventDefault();


    console.log("miFuncion1 se ha ejecutado");
    var select = document.getElementById('filtro');
var filtro = select.value;
var tipo=select.options[select.selectedIndex].text;
 var val1 = document.getElementById('inputId');
var valor = val1.value;
 var val2 = document.getElementById('inputId2');
var valor2 = val2.value;
var radios = document.getElementsByName('mema');  
    // Iterar sobre los radios para encontrar el seleccionado
   var valorSeleccionado="asc";
    for (var i = 0; i < radios.length; i++) {
        if (radios[i].checked) {
            valorSeleccionado = radios[i].value;
            break;
        }
        else
        {
           valorSeleccionado="asc" 
        }
    }

 var tablas = document.getElementById('tabla_datos');
    
    // Obtener el atributo 'name' de la tabla
    var tabla = tablas.getAttribute('name');
var label = document.getElementById('campos');
var nombrecampos = label.textContent;


//alert("Has activado el archivo JavaScript!");
//    alert(filtro)
//      alert(valorSeleccionado)
//      alert(tabla)
//        alert(tipo)
//        alert(valor)
//          alert(valor2)
//          alert(nombrecampos)
//    console.log(filtro);
//    console.log(valorSeleccionado);
//    console.log(tabla);
//    console.log(tipo);
//    console.log(valor);
//    console.log(valor2);
//    console.log(nombrecampos);
$(document).ready(function(){
    /* TODO: Listar informacion en el datatable js */
    $('#tabla_datos').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
         "ordering": false,
          "searching": false, 
        buttons: BOTONES_FILTRO,
        /* Cuando esta tabla termina de armarse hay que volver a poner el menu
           Opciones: DataTables acaba de tirar el contenedor viejo con todo
           lo que tenia adentro. */
        "initComplete": function () {
            if (typeof barraDeOpciones === 'function') { barraDeOpciones(); }
        },
        "ajax":{
            url:"../../compartidos/funciones2.php?op=filtrar",
            type:"post",
           data:{tabla:tabla,nombrecampos:nombrecampos,filtro:filtro,valor:valor,valor2:valor2,orden:valorSeleccionado,tipo:tipo}
   
        },
        
        "bDestroy": true,
        "responsive": true,
        "bInfo":true,
        "paging": (typeof window.esModulos !== 'undefined' && window.esModulos) ? false : true,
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
            "sSearch":         "Buscar:",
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
 

    }
    
    
    
    
function miFuncion2(e) {
// console.log("miFuncion2 se ha ejecutado");

 var tablas = document.getElementById('tabla_datos');
    var tabla = tablas.getAttribute('name');
var label = document.getElementById('campos');
var nombrecampos = label.textContent;


/* ACA HABIA CUATRO alert() DE DEPURACION, Y COLGABAN LA PANTALLA.

   Un alert() detiene el navegador hasta que alguien aprieta Aceptar: la
   grilla no se vuelve a dibujar y la pantalla queda como muerta. En
   miFuncion1 (mas arriba) los mismos alert ya estaban comentados; aca
   habian quedado vivos, igual que pasaba en productos.

   Si hace falta mirar estos valores, usar console.log y la consola del
   navegador, que no bloquea nada. */
// alert("Has activado el archivo JavaScript!");
// alert(tabla)
// alert(nombrecampos)
$(document).ready(function(){
    $('#tabla_datos').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
         "ordering": false,
          "searching": false, 
        buttons: BOTONES_FILTRO,
        /* Cuando esta tabla termina de armarse hay que volver a poner el menu
           Opciones: DataTables acaba de tirar el contenedor viejo con todo
           lo que tenia adentro. */
        "initComplete": function () {
            if (typeof barraDeOpciones === 'function') { barraDeOpciones(); }
        },
        "ajax":{
            url:"../../compartidos/funciones2.php?op=borrar",
            type:"post",
           data:{tabla1:tabla,nombrecampos1:nombrecampos}
        },
        "bDestroy": true,
        "responsive": true,
        "bInfo":true,
        "paging": (typeof window.esModulos !== 'undefined' && window.esModulos) ? false : true,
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
            "sSearch":         "Buscar:",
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
    
    }




function init(){
    $("#filtro_form1").on("submit",function(e){
 miFuncion1(e);
    });
}
function init2(){
    $("#filtro_form1").on("reset",function(e){
 miFuncion2(e);
    });
}



init();
init2();

