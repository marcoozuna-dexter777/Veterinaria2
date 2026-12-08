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
        buttons: [
            'copiarHtml5',
            'excelHtml5',
            'csvHtml5',
        ],
        "ajax":{
            url:"../../compartidos/funciones2.php?op=filtrar7",
            type:"post",
           data:{tabla:tabla,nombrecampos:nombrecampos,filtro:filtro,valor:valor,valor2:valor2,orden:valorSeleccionado,tipo:tipo}
   
        },
        
        "bDestroy": true,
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
console.log("miFuncion2 se ha ejecutado");

 var tablas = document.getElementById('tabla_datos');
    var tabla = tablas.getAttribute('name');
var label = document.getElementById('campos');
var nombrecampos = label.textContent;


alert("Has activado el archivo JavaScript!");
    alert(tabla)
      alert(nombrecampos)
      alert(tabla)
$(document).ready(function(){
    $('#tabla_datos').DataTable({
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
            url:"../../compartidos/funciones2.php?op=borrar7",
            type:"post",
           data:{tabla1:tabla,nombrecampos1:nombrecampos}
        },
        "bDestroy": true,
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

$('#tabla_datos thead').on('click', 'th', function () {
  const columna = $(this).text().trim();
  console.log("Cabecera clickeada:", columna);

  // Mostrar el formulario
  $('#filtro_form1').show(); // o .fadeIn(), .slideDown(), etc.
});



init();
init2();





