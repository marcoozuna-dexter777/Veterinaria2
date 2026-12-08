if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}


function miFuncion1(e) {
        e.preventDefault();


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
    var tablaFiltrada = $('#tabla_datos').DataTable({
        /* LAS MISMAS TRES COSAS QUE LA GRILLA NORMAL.

           Este init decia aServerSide: true y searching: false, asi que al
           aplicar un filtro desaparecia el buscador de la grilla: quedabas
           con 4 filas y sin forma de buscar adentro de esas 4.

           Y el server-side era mentira igual que en la grilla normal:
           funciones2.php?op=filtrar_productos devuelve TODAS las filas que
           cumplen el filtro e informa como total la cantidad que acaba de
           mandar. Si se declara server-side, el paginado pide la pagina 2 y
           recibe la lista entera otra vez. */
        processing: true,
        serverSide: false,
        /* dom SIN la 'f': la caja "Buscar:" de DataTables no se dibuja.

           Las letras de dom son los bloques que DataTables pinta alrededor
           de la tabla: B botones, f el buscador, r el "Procesando", t la
           tabla, i la linea de informacion, p el paginado. Sacando la f se
           va la caja y queda todo lo demas.

           Se saca la caja, NO la funcion: searching sigue en true. Ponerlo
           en false apagaria el filtrado del lado del cliente por completo, y
           esta pantalla ya tiene su propio filtro -el boton Opciones-, que
           busca contra la base y por campo.

           Ese buscador ademas enganiaba: filtraba SOLO las filas ya
           cargadas, asi que con un catalogo grande parecia decir "no existe"
           cuando el producto estaba en la pagina siguiente. */
        dom: 'Brtip',
        ordering: false,
        searching: true,
        paging: true,
        info: true,
        pageLength: 25,
        /* LOS MISMOS BOTONES QUE EL INIT NORMAL, Y ESCONDIDOS.

           Antes cada init tenia su propia lista escrita a mano y las dos
           decian cosas distintas -una hasta decia 'copiarHtml5', que no es
           un nombre de boton valido de DataTables-. Ademas salian a la vista
           sin los id que usa el menu Opciones, asi que despues de filtrar el
           Excel y el CSV del menu apuntaban a botones que ya no existian. */
        buttons: [
            {
                extend: 'excelHtml5',
                title: 'Productos',
                className: 'd-none',
                attr: { id: 'btnExcelHidden' }
            },
            {
                extend: 'csvHtml5',
                title: 'Productos',
                className: 'd-none',
                attr: { id: 'btnCsvHidden' }
            }
        ],
        "ajax":{
            url:"../../compartidos/funciones2.php?op=filtrar_productos",
            type:"post",
            data:{tabla:tabla,nombrecampos:nombrecampos,filtro:filtro,valor:valor,valor2:valor2,orden:valorSeleccionado,tipo:tipo},

            /* EL ERROR TIENE QUE LLEGAR A LA PANTALLA.

               La grilla se inicializa con $.fn.dataTable.ext.errMode = 'none',
               que le dice a DataTables que no avise nada. Sin este error() un
               filtro que falla no mostraba ABSOLUTAMENTE NADA: la grilla
               quedaba como estaba y el usuario no se enteraba.

               Medido el 2026-11-01: filtrando CODIGO PRODUCTO (numerica) por
               el texto "hola", el servidor contestaba un Fatal error de PHP en
               crudo. Eso ya se arreglo del lado del servidor -ahora contesta
               500 con un mensaje en castellano- pero sin este enganche ese
               mensaje no se veia igual.

               El 401 de sesion vencida NO se atiende aca: lo toma el
               manejador global de html/sesion_vencida.js, que es uno para
               toda la pantalla. */
            error: function (xhr) {
                if (xhr && xhr.status === 401) { return; }

                var msg = 'No se pudo aplicar el filtro.';
                try {
                    var j = JSON.parse(xhr.responseText);
                    if (j && j.error) { msg = j.error; }
                } catch (e) {}

                if (typeof Swal !== 'undefined') {
                    Swal.fire({ title: 'El filtro no se pudo aplicar',
                                text: msg, icon: 'error' });
                } else {
                    $('#tabla_datos_processing').hide();
                    $('#totalRegistros').text(msg);
                }
            }
        },
        
        "bDestroy": true,
        "responsive": true,
        "bInfo":true,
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

    /* EL MENU OPCIONES, REPUESTO A MANO.

       Aca habia un initComplete que llamaba a barraDeOpcionesProductos().
       NO se ejecutaba nunca: medido el 2026-11-01, despues de filtrar la
       configuracion de la tabla queda con fnInitComplete en undefined, o sea
       que DataTables ni siquiera recibio esa opcion. No se por que la
       descarta y no lo voy a adivinar.

       Lo que si esta comprobado es que el init de la grilla normal
       (funciones_productos.js) no usa initComplete: llama a la funcion justo
       despues de crear la tabla, y ahi el menu aparece. Se hace lo mismo.

       Funciona porque DataTables arma .dt-buttons en el momento de
       inicializar -lo que llega despues por ajax son las filas, no la
       barra-. */
    if (typeof barraDeOpcionesProductos === 'function') {
        barraDeOpcionesProductos();
    }

    });
 

    }
    
    
    
    
function miFuncion2(e) {

    /* BORRAR FILTRO = VOLVER A LA GRILLA DEL ARRANQUE, NO ARMAR OTRA.

       Aca habia un init entero de DataTables que pegaba a
       compartidos/funciones2.php?op=borrar_productos. Dos problemas, los
       dos medidos el 2026-11-01:

       1) Esa consulta NO devuelve lo mismo que el listado normal. Daba 29
          filas y 51 columnas contra 27 filas y 50 columnas, porque mostraba
          los productos 1059 (Inactivo) y 1063 (Pendiente), que la pantalla
          normal no lista. Limpiar el filtro te cambiaba la pantalla por
          otra parecida.

       2) Decia searching: false, asi que al limpiar el filtro desaparecia
          el buscador de la grilla.

       Y antes de todo eso habia cuatro alert() de depuracion vivos, que
       trababan el navegador hasta que alguien apretaba Aceptar: eso era lo
       que hacia parecer que la pantalla se colgaba. En miFuncion1 los
       mismos alert ya estaban comentados.

       Ahora se llama a la funcion que arma la grilla al entrar, que esta en
       funciones_productos.js. Si manana cambia el listado, cambia en un
       solo lugar y el filtro no se queda atras. */
    if (typeof window.grillaNormalProductos === 'function') {
        window.grillaNormalProductos();
    } else {
        /* Si por lo que sea no esta cargado el otro archivo, se avisa en
           pantalla en vez de dejar la grilla como quedo. */
        if (typeof Swal !== 'undefined') {
            Swal.fire({ title: 'No se pudo limpiar el filtro',
                        text: 'Recarga la pantalla.', icon: 'error' });
        }
    }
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





