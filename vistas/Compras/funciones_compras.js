/* =========================================================================
   CONTROL DE DEPENDENCIAS  (punto 33)
   -------------------------------------------------------------------------
   Este archivo no se basta solo. Necesita, EN ESTE ORDEN:

     1. jQuery, Bootstrap, DataTables y SweetAlert2   (vistas/html/js.php)
     2. Listar.js y Filtro.js                          (vistas/Clases/)
     3. El HTML del modal                              (formulario_compras.php)
     4. recien despues, este archivo

   Ese orden no estaba declarado en ningun lado: vivia unicamente en el orden
   de las etiquetas <script> al final de index.php. Si alguien las reordena, o
   copia el modulo y se olvida de una, esto falla en silencio o a medias -"$
   no esta definido", "initTablaDatos no es una funcion"- y la grilla queda
   vacia sin ningun cartel. Es el mismo tipo de error que ya nos paso con
   tailwind.config, que estaba antes del script que define tailwind.

   Esto no arregla el orden: lo DENUNCIA. Si falta algo lo dice con nombre y
   apellido, en vez de reventar treinta lineas mas abajo con un undefined.
   Convierte una tarde de buscar en el lugar equivocado en diez segundos.
   ========================================================================= */
(function () {

    var faltan = [];

    if (typeof window.jQuery === 'undefined') {
        /* Sin jQuery no hay nada que hacer, ni siquiera avisar con estilo. */
        console.error('[Compras] Falta jQuery. Revisa que vistas/html/js.php se cargue ANTES que funciones_compras.js en index.php.');
        return;
    }

    if (typeof window.bootstrap        === 'undefined') { faltan.push('Bootstrap (vistas/html/js.php)'); }
    if (typeof jQuery.fn.DataTable     === 'undefined') { faltan.push('DataTables (vistas/html/js.php)'); }
    if (typeof window.Swal             === 'undefined') { faltan.push('SweetAlert2 (vistas/html/js.php)'); }
    if (typeof window.initTablaDatos   !== 'function')  { faltan.push('initTablaDatos (vistas/Clases/Listar.js)'); }
    if (typeof window.initFiltroTabla  !== 'function')  { faltan.push('initFiltroTabla (vistas/Clases/Filtro.js)'); }

    if (faltan.length) {
        console.error('[Compras] Falta cargar esto ANTES de funciones_compras.js:\n  - '
                    + faltan.join('\n  - ')
                    + '\nRevisa el orden de las etiquetas <script> al final de vistas/Compras/index.php.');
    }

    /* El modal se comprueba aparte porque el HTML llega por include y podria
       no estar todavia si alguien mueve el require. */
    jQuery(function () {
        if (!document.getElementById('modalcomp')) {
            console.error('[Compras] No esta el modal #modalcomp en la pagina. '
                        + 'Revisa que index.php incluya ./formulario_compras.php.');
        }
    });

})();


/* =========================================================================
   HELPERS COMPARTIDOS DE LA TABLA DE DETALLE (#tabla_datos_compras)
   ========================================================================= */

// Indice incremental para los name="productos[N][...]".
// Con el indice fijo en 0 PHP solo conservaba el ultimo producto.
var filaIndexCompras = 0;

/* Ids de lineas de detalle que el usuario saco de la grilla y que hay que
   borrar de la base al guardar.

   Why: "Eliminar filas" solo hacia tabla.rows(...).remove(), o sea que la fila
   desaparecia de la pantalla pero seguia en Detalles_Compras y reaparecia al
   reabrir la compra.

   Se lleva una lista explicita en vez de deducirla en el servidor ("borrar lo
   que no vino en el POST"): asi, si el grid se queda vacio por un error de JS,
   un guardado no borra el detalle entero. Solo se borra lo que el usuario pidio
   borrar. */
var detallesEliminados = [];

// Devuelve la instancia de DataTable si ya fue inicializada, si no null.
function tablaCompras() {
    return $.fn.DataTable.isDataTable('#tabla_datos_compras')
        ? $('#tabla_datos_compras').DataTable()
        : null;
}

// Construye una fila del detalle.
// ORDEN DE COLUMNAS: check | codigo | producto | PRECIO | CANTIDAD | total
// (debe coincidir con el array "columns" del DataTable y con el calculo
//  de total que lee td:eq(3)=precio y td:eq(4)=cantidad)
// Escapa comillas para que un nombre con " no rompa el atributo value
function attr(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

function filaCompra(d) {
    d = d || {};
    var i = filaIndexCompras++;

    /* El SP no siempre llama a la columna igual: puede venir como
       nombre_producto, nombre o producto. Antes solo se leia
       nombre_producto y la columna Producto salia vacia. */
    var nombreProducto = d.nombre_producto || d.nombre || d.producto || '';

    /* El id de la linea de detalle viaja en un hidden pegado al checkbox.

       Why: sin esto, editar una compra DUPLICABA el detalle. buscar_2 si
       devuelve codigo_detalle_compra por cada linea, pero la fila no lo
       llevaba a ningun lado, asi que al guardar el controlador leia
       $prod["codigo_detalle_compra"] y siempre le llegaba null. Con null,
       GuardarActualizarCompraDetalle entiende "linea nueva" e INSERTA: cada
       vez que se guardaba una compra existente se agregaba otra vez todo el
       detalle, aunque no se hubiera tocado nada.

       En una fila nueva d.codigo_detalle_compra es undefined -> attr()
       devuelve '' -> el controlador manda null -> inserta. Que es lo
       correcto para una linea que todavia no existe. */
    return [
        '<input type="checkbox" class="fila-check" name="productos[' + i + '][check]">' +
        '<input type="hidden" class="detalle-id" name="productos[' + i + '][codigo_detalle_compra]" value="' + attr(d.codigo_detalle_compra) + '">',
        '<input type="text"   class="codigo"   name="productos[' + i + '][codigo_producto]" value="' + attr(d.codigo_producto) + '">',
        '<input type="text"   class="producto" name="productos[' + i + '][producto]" value="' + attr(nombreProducto) + '" readonly>',
        '<input type="number" class="precio"   name="productos[' + i + '][precio]"   value="' + attr(d.precio) + '">',
        '<input type="number" class="cantidad" name="productos[' + i + '][cantidad]" value="' + attr(d.cantidad) + '">',
        '<input type="number" class="total"    name="productos[' + i + '][total]"    value="' + attr(d.valor_total) + '" readonly>'
    ];
}

/* Estilos de cabecera / celdas / inputs del GRID DE DETALLE (el del modal).

   IMPORTANTE: todos los selectores van scopeados a #tabla_datos_compras_wrapper.
   Las clases .dataTables_scrollHead / .dataTables_scrollBody las genera
   DataTables para CUALQUIER tabla con scrollY, incluido el listado
   #tabla_datos de atras. Sin el prefijo, abrir el modal le pintaba al listado
   la cabecera gris con bordes negros y le forzaba width:100% a la tabla del
   cuerpo (estilos inline, que sobreviven al cierre del modal): el listado
   quedaba distinto a como estaba antes de abrirlo. */
var WRAP_DET = '#tabla_datos_compras_wrapper ';

function estilosTablaCompras() {

    $(WRAP_DET + '.dataTables_scrollHead th').css({
        'background-color': '#d6d6d6',
        'color': '#000',
        'font-weight': 'bold',
        'text-align': 'center',
        'border': '1px solid #000',
        'padding': '4px 6px'
    });

    $(WRAP_DET + '.dataTables_scrollHead table th:last-child').css({
        'border-right': '1px solid #000'
    });

    $(WRAP_DET + '.dataTables_scrollHead table, ' +
      WRAP_DET + '.dataTables_scrollBody table').css({
        'border-collapse': 'collapse',
        'width': '100%'
    });

    // Eliminar separacion entre header y body
    $(WRAP_DET + '.dataTables_scrollHead').css({ 'margin-bottom': '0px' });
    $(WRAP_DET + '.dataTables_scrollBody').css({ 'margin-top': '0px', 'border-top': '0px' });

    $('#tabla_datos_compras tbody td').css({
        'padding': '0',
        'border': '1px solid #888',
        'height': '22px',
        'vertical-align': 'middle'
    });

    $('#tabla_datos_compras input').css({
        'border': 'none',
        'width': '98%',
        'height': '22px',
        'box-sizing': 'border-box',
        'padding': '2px 4px',
        'outline': 'none',
        'font-size': '13px'
    });
}

// Deja el modal en blanco (cabecera + detalle).
function limpiarFormularioCompras() {
    var form = document.getElementById('comp_form');
    if (form) { form.reset(); }
    $('#codigo_compras').val('');
    actualizarBotonEliminar();

    var t = tablaCompras();
    if (t) { t.clear().draw(); }
    filaIndexCompras = 0;
    detallesEliminados = [];   // formulario nuevo: no hay nada pendiente de borrar
    $('#comp_form').removeClass('validado');   // sin avisos rojos hasta que se intente guardar

    /* Fecha de hoy por defecto en un alta.

       Why: form.reset() deja la fecha vacia y habia que escribirla siempre. Y
       una fecha vacia que llegaba al procedimiento se guardaba como
       1900-01-01, que es el cero de SQL Server: asi quedo la compra 16.
       El input type="date" necesita el formato AAAA-MM-DD, no el local. */
    var hoy = new Date();
    var mm  = String(hoy.getMonth() + 1).padStart(2, '0');
    var dd  = String(hoy.getDate()).padStart(2, '0');
    $('#fecha').val(hoy.getFullYear() + '-' + mm + '-' + dd);

    /* Una compra nueva nace en Borrador. form.reset() repone el value del
       HTML, pero un alta despues de haber abierto una compra aprobada
       dejaria "Aprobado" en pantalla si esto no estuviera. */
    $('#estado_txt').val('Borrador');

    /* El origen no es parte del formulario que se edita: se pone al entrar
       desde una solicitud y se limpia en cualquier otro caso. Si quedara
       pegado, la compra siguiente se guardaria como si tambien hubiera
       salido de esa solicitud. */
    $('#codigo_solicitud').val('');
    $('#aviso_origen_sc').hide().text('');
}


/* =========================================================================
   APERTURA DEL MODAL: UNA SOLA ACCION PENDIENTE
   -------------------------------------------------------------------------
   Antes cada apertura registraba su propio $('#modalcomp').one('shown.bs.modal').
   Si el evento 'shown' no llegaba a dispararse -- porque el modal ya estaba
   visible, o porque se hizo click mientras el anterior todavia se cerraba --
   ese handler quedaba EN COLA y se ejecutaba en la apertura siguiente, encima
   del handler nuevo. Resultado: la compra que se abria no era la que se hizo
   click, o el modal salia en blanco. Ahora hay una sola accion pendiente.
   ========================================================================= */
var accionModalPendiente = null;

function abrirModalCompra(accion) {
    var $modal = $('#modalcomp');

    // Modal ya visible -> 'shown.bs.modal' NO se vuelve a disparar
    if ($modal.hasClass('show')) {
        accionModalPendiente = null;
        accion();
        return;
    }

    accionModalPendiente = accion;   // reemplaza cualquier pendiente anterior
    $modal.modal('show');
}

$(document).on("click","#btnnuevo",function(){

    limpiarFormularioCompras();
    $('#lbltitulo').html('Nuevo Registro');

    /* Alta: los sellos se ven pero vacios. Todavia no hay nada que auditar,
       y limpiarlos evita que queden los de la compra anterior. */
    $('#aud_fecha_alta, #aud_fecha_modificacion, #aud_creada_por, ' +
      '#aud_modificada_por, #aud_fecha_baja').val('');

    // El DataTable recien existe despues de 'shown.bs.modal'
    abrirModalCompra(function () {
        var t = tablaCompras();
        if (!t) { return; }
        t.clear();
        filaIndexCompras = 0;
        t.row.add(filaCompra()).draw(false);   // una unica fila vacia, solo al dar de alta
        estilosTablaCompras();
        t.columns.adjust().draw(false);
    });
});
//$(document).ready(function () {
//    var tabla;
//
//    // Crear encabezado manualmente
//    var encabezado = `
//        <thead>
//            <tr>
//                <th>CÓDIGO</th>
//                <th>PRODUCTO</th>
//                <th>PRECIO</th>
//                <th>CANTIDAD</th>
//                <th>TOTAL</th>
//            </tr>
//        </thead>
//    `;
//    $('#tabla_datos_compras').html(encabezado);
//
//    $('#modalcomp').on('shown.bs.modal', function () {
//        if (!$.fn.DataTable.isDataTable('#tabla_datos_compras')) {
//            tabla = $('#tabla_datos_compras').DataTable({
//                dom: 'Bfrtip',
//                ordering: false,
//                searching: false,
//                paging: false,
//                info: false,
//                autoWidth: false,
////                  scrollX: true,
//                scrollY: "300px", 
//                buttons: [
//                    {
//                        text: '➕ Agregar fila',
//                        className: 'btn btn-primary btn-sm',
//                        action: function () {
//                            tabla.row.add([
//                                '<input type="text" class="codigo">',
//                                '<input type="text" class="producto" readonly>',
//                                '<input type="number" class="precio">',
//                                '<input type="number" class="cantidad">',
//                                '<input type="number" class="total" readonly>'
//                            ]).draw(false);
//                        }
//                    }
//                ],
//                language: { emptyTable: "Sin datos" }
//            });
//
//            // 🔥 Fila inicial
//            tabla.row.add([
//                '<input type="text" class="codigo">',
//                '<input type="text" class="producto" readonly>',
//                '<input type="number" class="precio">',
//                '<input type="number" class="cantidad">',
//                '<input type="number" class="total" readonly>'
//            ]).draw(false);
//        }
//    });
//});

// Escuchar cambios en los checkboxes

$(document).on('change', '.fila-check', function () {
    var fila = $(this).closest('tr'); // obtener la fila completa
    if ($(this).is(':checked')) {
        fila.addClass('fila-seleccionada'); // agregar clase si está marcado
    } else {
        fila.removeClass('fila-seleccionada'); // quitar clase si se desmarca
    }
});
//$(document).ready(function () {
//
//    var tabla;
//
//    $('#modalcomp').on('shown.bs.modal', function () {
//
//        if (!$.fn.DataTable.isDataTable('#tabla_datos_compras')) {
//
//            tabla = $('#tabla_datos_compras').DataTable({
//
//                dom: 'Bfrtip',
//                ordering: false,
//                searching: false,
//                paging: false,
//                info: false,
//                autoWidth: false,
//
//                scrollX: true,
//                scrollY: "300px",
//                scrollCollapse: true,
//
//                columns: [
//                    { title: "" },
//                    { title: "Código" },
//                    { title: "Producto" },
//                    { title: "Precio" },
//                    { title: "Cantidad" },
//                    { title: "Total" }
//                ],
//
//                columnDefs: [
//                    { targets: 0, width: "40px", className: "text-center" },
//                    { targets: 1, width: "50px" },
//                    { targets: 2, width: "300px" },
//                    { targets: 3, width: "100px" },
//                    { targets: 4, width: "100px" },
//                    { targets: 5, width: "100px" }
//                ],
//
//                buttons: [
//                    {
//                        text: '➕ Agregar fila',
//                        className: 'btn btn-primary btn-sm',
//                        action: function () {
//
//                            tabla.row.add([
//                                '<input type="checkbox" class="fila-check">',
//                                '<input type="text" class="codigo">',
//                                '<input type="text" class="producto" readonly>',
//                                '<input type="number" class="precio">',
//                                '<input type="number" class="cantidad">',
//                                '<input type="number" class="total" readonly>'
//                            ]).draw(false);
//                            
//                                     // 🔥 Aplicar estilos a nuevas filas
//                            $('#tabla_datos_compras tbody td').css({
//                                'padding': '0',
//                                'border': '1px solid #ccc',
//                                'height': '22px',
//                                'vertical-align': 'middle'
//                            });
//
//                            $('#tabla_datos_compras input').css({
//                                'border': 'none',
//                                'width': '100%',
//                                'height': '22px',
//                                'box-sizing': 'border-box',
//                                'padding': '2px 4px',
//                                'outline': 'none',
//                                'font-size': '13px'
//                            });
//
//                        }
//                    },
//                    {
//                        text: '🗑️ Eliminar filas',
//                        className: 'btn btn-danger btn-sm',
//                        action: function () {
//
//                            tabla.rows(function (idx, data, node) {
//                                return $(node).find('.fila-check').is(':checked');
//                            }).remove();
//
//                            tabla.draw(false);
//
//                        }
//                    }
//                ],
//
//                language: {
//                    emptyTable: "Sin datos"
//                },
//
// initComplete: function () {
//
//                    // =========================
//                    // HEADER STYLES
//                    // =========================
//                    $('.dataTables_scrollHead th').css({
//                        'background-color': '#d6d6d6',
//                        'color': '#000',
//                        'font-weight': 'bold',
//                        'text-align': 'center',
//                        'border': '1px solid #000',
//                        'padding': '4px 6px'
//                    });
//
//                    $('.dataTables_scrollHead table th:last-child').css({
//                        'border-right': '1px solid #000'
//                    });
//
//                    $('.dataTables_scrollHead table, .dataTables_scrollBody table').css({
//                        'border-collapse': 'collapse',
//                        'width': '100%'
//                    });
//
//                    // =========================
//                    // 🔥 CELDAS
//                    // =========================
//                    $('#tabla_datos_compras tbody td').css({
//                        'padding': '0',
//                        'border': '1px solid #ccc',
//                        'height': '22px',
//                        'vertical-align': 'middle'
//                    });
//
//                    // =========================
//                    // 🔥 INPUTS
//                    // =========================
//                    $('#tabla_datos_compras input').css({
//                        'border': 'none',
//                        'width': '100%',
//                        'height': '22px',
//                        'box-sizing': 'border-box',
//                        'padding': '2px 4px',
//                        'outline': 'none',
//                        'font-size': '13px'
//                    });
//
//                }
//            });
//
//            // fila inicial
//               tabla.row.add([
//                '<input type="checkbox" class="fila-check">',
//                '<input type="text" class="codigo">',
//                '<input type="text" class="producto" readonly>',
//                '<input type="number" class="precio">',
//                '<input type="number" class="cantidad">',
//                '<input type="number" class="total" readonly>'
//            ]).draw(false);
//
//            // 🔥 Aplicar estilos a la fila inicial
//            $('#tabla_datos_compras tbody td').css({
//                'padding': '0',
//                'border': '1px solid #ccc',
//                'height': '22px',
//                'vertical-align': 'middle'
//            });
//
//            $('#tabla_datos_compras input').css({
//                'border': 'none',
//                'width': '100%',
//                'height': '22px',
//                'box-sizing': 'border-box',
//                'padding': '2px 4px',
//                'outline': 'none',
//                'font-size': '13px'
//            });
//
//            tabla.columns.adjust();
//
//            setTimeout(function () {
//                tabla.columns.adjust().draw(false);
//            }, 150);
//
//        } else {
//
//            tabla.columns.adjust().draw(false);
//
//        }
//
//    });
//
//});

$(document).ready(function () {

    var tabla;

    $('#modalcomp').on('shown.bs.modal', function () {

        if (!$.fn.DataTable.isDataTable('#tabla_datos_compras')) {

            tabla = $('#tabla_datos_compras').DataTable({

                dom: 'Bfrtip',
                ordering: false,
                searching: false,
                paging: false,
                info: false,
                autoWidth: false,

                scrollX: true,
                scrollY: "300px",
                scrollCollapse: true,

                columns: [
                    { title: "" },
                    { title: "Código" },
                    { title: "Producto" },
                    { title: "Precio" },
                    { title: "Cantidad" },
                    { title: "Total" }
                ],

                columnDefs: [
                    { targets: 0, width: "40px", className: "text-center" },
                    { targets: 1, width: "50px" },
                    { targets: 2, width: "300px" },
                    { targets: 3, width: "100px" },
                    { targets: 4, width: "100px" },
                    { targets: 5, width: "100px" }
                ],

                buttons: [
                    {
          text: '➕ Agregar fila',
className: 'btn btn-primary btn-sm',
action: function () {

    // Indice incremental: antes todas las filas se llamaban productos[0][...]
    tabla.row.add(filaCompra()).draw(false);

    estilosTablaCompras();

    // =========================
    // REAJUSTAR COLUMNAS
    // =========================
    tabla.columns.adjust().draw(false);

    // =========================
    // FORZAR ANCHOS EN LA ÚLTIMA FILA
    // =========================
    $('#tabla_datos_compras tbody tr:last td:eq(0)').css('width', '40px');
    $('#tabla_datos_compras tbody tr:last td:eq(1)').css('width', '50px');
    $('#tabla_datos_compras tbody tr:last td:eq(2)').css('width', '300px');
    $('#tabla_datos_compras tbody tr:last td:eq(3)').css('width', '100px');
    $('#tabla_datos_compras tbody tr:last td:eq(4)').css('width', '100px');
    $('#tabla_datos_compras tbody tr:last td:eq(5)').css('width', '100px');

}
                    }
                    ,
                  {
                        text: '🗑️ Eliminar filas',
                        className: 'btn btn-danger btn-sm',
                        action: function () {

                            var seleccionadas = tabla.rows(function (idx, data, node) {
                                return $(node).find('.fila-check').is(':checked');
                            });

                            /* Antes de sacarlas de la pantalla, anotar cuales
                               existen en la base para borrarlas al guardar.
                               Una fila recien agregada no tiene id: esa no se
                               anota, alcanza con no mandarla. */
                            $(seleccionadas.nodes()).find('input.detalle-id').each(function () {
                                var id = $.trim($(this).val() || '');
                                if (id !== '' && detallesEliminados.indexOf(id) === -1) {
                                    detallesEliminados.push(id);
                                }
                            });

                            seleccionadas.remove();

                            tabla.draw(false);

                            /* Sin esto el total de la cabecera se queda con
                               las lineas borradas adentro. */
                            sumarTotalCompra();

                        }
                    }
                    
                ],

                language: {
                    emptyTable: "Sin datos"
                },

                initComplete: function () {
                    estilosTablaCompras();
                }

            });

            // NOTA: se elimino la fila vacia que se agregaba siempre aqui.
            // Era la causa de la "linea en blanco": al abrir el modal desde el
            // listado se sumaba esta fila vacia a la fila cargada por AJAX.
            // La fila vacia ahora solo se agrega en el flujo de #btnnuevo.

            estilosTablaCompras();
            tabla.columns.adjust();

         // medir y corregir padding-right del header para compensar scrollbar
setTimeout(function () {
  // Scopeado al grid del modal: sin el prefijo tambien le tocaba el header
  // del listado #tabla_datos y le dejaba un padding-right inline.
  var $headInner = $(WRAP_DET + '.dataTables_scrollHeadInner');
  var $bodyWrap  = $(WRAP_DET + '.dataTables_scrollBody');

  if ($headInner.length && $bodyWrap.length) {
    // ancho visible del contenedor del body vs ancho de su tabla -> scrollbar width
    var bodyWrapWidth = $bodyWrap[0].clientWidth;            // ancho interior sin scrollbar
    var bodyScrollWidth = $bodyWrap[0].scrollWidth;         // ancho total del contenido
    var scrollbarWidth = Math.max(0, bodyScrollWidth - bodyWrapWidth);

    // aplicar padding-right solo si es necesario
    if (scrollbarWidth > 0) {
      $headInner.css('padding-right', scrollbarWidth + 'px');
    } else {
      // si no hay scrollbar, dejar que DataTables gestione o limpiar override
      $headInner.css('padding-right', '');
    }

    // forzar recálculo de columnas
    tabla.columns.adjust().draw(false);
    console.log('Scrollbar width:', scrollbarWidth, 'px — padding-right ajustado en header.');
  }
}, 80);


        } else {

            tabla.columns.adjust().draw(false);

        }

    });

});



/* Busca el codigo en las demas filas del detalle.
   Se recorre con la API de DataTables y no con un selector del DOM porque con
   scrollY la tabla queda partida en dos y un $('#tabla...').find() no siempre
   ve todas las filas. */
function productoRepetidoEnGrilla(codigo, $inputActual) {
    var tabla = tablaCompras();
    if (!tabla) { return false; }

    var repetido = false;

    $(tabla.rows().nodes()).find('input.codigo').each(function () {
        if (this === $inputActual[0]) { return; }          // la fila que se esta editando no cuenta
        if ($.trim($(this).val() || '') === codigo) { repetido = true; }
    });

    return repetido;
}

$('#tabla_datos_compras').on('keydown blur', 'input.codigo, input.precio, input.cantidad', function(e) {
    // Detectar Enter (13), Tab (9) o blur (cuando se pierde el foco)
    if (e.type === 'blur' || e.keyCode === 13 || e.keyCode === 9) {
        let $input = $(this);
        let $row = $input.closest('tr');

        // --- Buscar producto por código (columna 1 -> nombre en columna 2) ---
        if ($input.hasClass('codigo')) {
            let codigo = $input.val().trim();

            /* Un producto una sola vez por compra. Se avisa apenas se escribe
               el codigo, no al guardar: asi no se pierde el resto de la carga.
               El servidor y la base tienen el mismo control; este es solo para
               que el usuario se entere a tiempo. */
            if (codigo !== '' && productoRepetidoEnGrilla(codigo, $input)) {
                $input.val('');
                $row.find('td:eq(2) input.producto').val('');
                Swal.fire({
                    title: 'Producto repetido',
                    text: 'El producto ' + codigo + ' ya esta cargado en otra linea de esta compra.',
                    icon: 'warning'
                });
                return;
            }

            if (codigo !== '') {
                $.ajax({
                    url: "../../controladores/compras.php?op=buscar",
                    method: 'POST',
                    data: { codigo_producto: codigo },
                    dataType: 'json',
                    success: function(resp) {
                        if (resp && resp.nombre) {
                            $row.find('td:eq(2) input.producto').val(resp.nombre);
                        } else {
                            $row.find('td:eq(2) input.producto').val('No encontrado');
                        }
                    },
                    error: function() {
                        $row.find('td:eq(2) input.producto').val('Error');
                    }
                });
            }
        }

        // --- Calcular total (columna 3 * columna 4 -> resultado en columna 5) ---
        let precio = parseFloat($row.find('td:eq(3) input.precio').val());
        let cantidad = parseFloat($row.find('td:eq(4) input.cantidad').val());

        if (!isNaN(precio) && !isNaN(cantidad)) {
            let total = precio * cantidad;
            $row.find('td:eq(5) input.total').val(total.toFixed(2));
        }

        sumarTotalCompra();
    }
});


/* =========================================================================
   EL TOTAL DE LA CABECERA.

   No existia. Las lineas se calculaban bien -precio x cantidad en cada
   fila- pero nadie las sumaba: el campo Total de arriba solo se llenaba al
   ABRIR una compra ya guardada, con el total que devolvia la base.

   O sea que en un alta el campo viajaba VACIO. Y viaja de verdad: guardar()
   manda new FormData(comp_form) y el input tiene name="total_compras", asi
   que la compra se guardaba con el total en blanco. No es cosmetico, es el
   importe de la orden.

   Suma la columna de totales de linea, que es la que ya esta calculada. Las
   filas vacias dan NaN y se saltean: el grid siempre tiene una fila en
   blanco al final esperando carga.
   ========================================================================= */
function sumarTotalCompra() {
    var suma = 0;

    /* Sobre el DOM y no sobre la API de DataTables a proposito: con paging
       desactivado son las mismas filas, y asi esta funcion sirve igual si se
       la llama antes de que la tabla termine de inicializarse. */
    $('#tabla_datos_compras tbody input.total').each(function () {
        var v = parseFloat($(this).val());
        if (!isNaN(v)) { suma += v; }
    });

    $('#total_compras').val(suma > 0 ? suma.toFixed(2) : '');
}



function guardar(e){
    e.preventDefault();

    // Captura todos los campos del formulario comp_form
    var formData = new FormData(document.getElementById("comp_form"));

    // Lineas que el usuario saco de la grilla y hay que borrar de la base
    detallesEliminados.forEach(function (id) {
        formData.append('eliminados[]', id);
    });

    /* Why dataType 'json': sin esto, un fatal de PHP (que sale como HTML
       con status 200) entraba por success: y el sistema decia "guardada
       correctamente" sin haber guardado nada. Con dataType, una respuesta
       que no sea JSON valido cae en error: como corresponde.

       Y aun con JSON valido, el servidor puede estar diciendo que fallo:
       por eso se mira data.success antes de cerrar el modal. El modal solo
       se cierra cuando el guardado se confirmo; si algo salio mal queda
       abierto para no perder lo cargado. */
    /* Bloquear el boton mientras el guardado esta en vuelo.

       Why: nada impedia apretar Guardar dos veces. Con el punto 41 cerrado el
       segundo envio ya no duplica el detalle (las lineas viajan con su id y se
       actualizan), pero en un ALTA los dos envios llegan sin codigo_compras y
       crean DOS compras. Se restaura en complete:, que corre tanto si salio
       bien como si fallo: si se restaurara solo en success:, un error dejaria
       el boton muerto y habria que cerrar el modal para reintentar. */
    var $btn = $('#btnguardar');
    var textoBoton = $btn.text();
    $btn.prop('disabled', true).text('Guardando...');

    $.ajax({
        url: "../../controladores/compras.php?op=guardar",
        type: "POST",
        data: formData,
        contentType: false,
        processData: false,
        dataType: "json",
        complete: function(){
            $btn.prop('disabled', false).text(textoBoton);
        },
        success: function(data){

            if (!data || data.success !== true) {
                console.error("Guardar: el servidor no confirmo el guardado.", data);
                Swal.fire({
                    title: 'No se guardo',
                    text: (data && data.error) ? data.error
                                               : 'El servidor no confirmo el guardado. El formulario queda abierto.',
                    icon: 'error'
                });
                return;
            }

            // Ya no recargamos tabla_datos_compras porque no aplica
            $('#modalcomp').modal('hide');

            // 'hidden.bs.modal' ya dispara recargarListadoCompras(), pero lo
            // pedimos tambien aqui por si el modal ya estuviera oculto.
            // El debounce de recargarListadoCompras() evita la doble peticion.
            recargarListadoCompras();

            Swal.fire({
                title: 'Compras',
                text: 'Guardada correctamente',
                icon: 'success'
            });
        },
        error: function(xhr, status, error){
            console.error("Error AJAX guardar:", status, error, xhr.responseText);

            var mensaje = 'No se pudo guardar la compra.';

            if (xhr.status === 401) {
                mensaje = 'Tu sesion expiro. Volve a iniciar sesion y carga la compra de nuevo.';
            } else if (xhr.responseJSON && xhr.responseJSON.error) {
                mensaje = xhr.responseJSON.error;
            } else if (status === 'parsererror') {
                mensaje = 'El servidor respondio algo que no es JSON. Mira la consola para ver que devolvio.';
            }

            Swal.fire({ title: 'Error', text: mensaje, icon: 'error' });
        }
    });
}

/* =====================================================================
   Enter no guarda: solo guarda el boton "Guardar Cambios".

   Why: los inputs de la grilla de detalle viven dentro de #comp_form, y
   el formulario tiene un <button type="submit"> (#btnguardar). Con esa
   combinacion el navegador aplica "implicit submission": Enter en
   cualquier campo de texto del formulario equivale a hacer clic en
   Guardar. Cargando productos eso disparaba el guardado a mitad de la
   carga, antes de terminar de completar las filas.

   El handler de arriba (keydown sobre input.codigo/precio/cantidad) usa
   Enter para buscar el producto y recalcular el total, pero nunca cancela
   la accion por defecto, asi que el submit seguia su curso.

   preventDefault() cancela solo esa accion por defecto; no detiene la
   propagacion. Ademas aquel handler esta ligado a #tabla_datos_compras,
   que es interior, asi que se ejecuta ANTES que este: la busqueda por
   codigo y el calculo del total siguen funcionando igual con Enter.

   Se deja #btnguardar como type="submit" a proposito: es lo que mantiene
   viva la validacion nativa de los campos required. Pasarlo a
   type="button" la perderia y habria que reimplementarla a mano.
   ===================================================================== */
function bloquearEnterEnFormulario(){
    $("#comp_form").on("keydown", function(e){
        if (e.key === "Enter" && e.target.tagName !== "TEXTAREA" && e.target.type !== "submit") {
            e.preventDefault();
        }
    });
}

/* Marca el formulario la primera vez que el navegador rechaza un campo.

   Why: los avisos rojos de "campo obligatorio" cuelgan de :invalid, y un
   <select required> sin elegir esta :invalid desde que se abre el modal. Sin
   esta marca, dar de alta mostraria los 6 mensajes en rojo de entrada. El CSS
   de formulario_compras.php los tiene ocultos mientras el form no tenga la
   clase 'validado'.

   El evento 'invalid' NO burbujea, por eso se escucha en fase de captura y con
   addEventListener y no con jQuery. */
function marcarValidacionAlIntentarGuardar(){
    var form = document.getElementById("comp_form");
    if (!form) { return; }
    form.addEventListener('invalid', function(){
        form.classList.add('validado');
    }, true);
}

/* Este archivo lo carga vistas/Compras/index.php, despues de Listar.js y
   Filtro.js y con cache busting por filemtime(). No se auto-registra ni se
   incluye desde formulario_compras.php: si se mueve el archivo o se toca el
   orden de los <script> de index.php, el modal deja de responder. */
function init(){
    $("#comp_form").on("submit",function(e){
        guardar(e);
    });
    bloquearEnterEnFormulario();
    marcarValidacionAlIntentarGuardar();
}
init();

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}



// DUPLICADO: este init inline de #tabla_datos hacia lo mismo que initTablaDatos()
// de vistas/Clases/Listar.js. Queda comentado para no inicializar la tabla dos
// veces; la version reutilizable es la de Listar.js.
//$(document).ready(function(){
//
//    $.fn.dataTable.ext.errMode = 'none';
//
//    var tabla = $('#tabla_datos').DataTable({
//        processing: true,
//        serverSide: true,
//        dom: 'Bfrtip',
//        ordering: false,
//        searching: false,
//        paging: false,
//        info: false,
//        scrollX: true,
//        fixedHeader: true,
//        scrollY: "400px",
//        scrollCollapse: true,
//        responsive: false,
//        autoWidth: false,
//        order: [[0, "desc"]],
//        buttons: [
//            {
//                extend: 'excelHtml5',
//                title: 'Productos',
//                className: 'd-none',
//                attr: { id: 'btnExcelHidden' }
//            },
//            {
//                extend: 'csvHtml5',
//                title: 'Productos',
//                className: 'd-none',
//                attr: { id: 'btnCsvHidden' }
//            }
//        ],
//            columnDefs: [
//        {
//            targets: 0, // columna "producto"
//            render: function (data, type, row) {
//                if (type !== 'display') { return data; }
//                // aaData viene como array posicional -> row.codigo_compra es undefined.
//                // El codigo ya esta en la propia celda (columna 0).
//                var codigo = (row && row.codigo_compra !== undefined) ? row.codigo_compra : data;
//                if (codigo === undefined || codigo === null) { codigo = ''; }
//                return '<a href="#" class="compra-link" data-id="' + String(codigo).replace(/"/g, '&quot;') + '">' + data + '</a>';
//            }
//        }
//    ],
//        ajax: {
//            url: "../../controladores/compras.php?op=listar",
//            type: "post"
//        },
//        destroy: true,
//        language: {
//            sProcessing: "Procesando...",
//            sZeroRecords: "No se encontraron resultados",
//            sEmptyTable: "Ningún dato disponible en esta tabla",
//            sLoadingRecords: "Cargando..."
//        },
//        drawCallback: function(settings) {
//            var total = this.api().rows().count();
//            $('#totalRegistros').text("Total de registros: " + total);
//        }
//    });
//
//    /* ======= MENÚ PERSONALIZADO ======= */
//    $('.dt-buttons').append(`
//      <div class="dropdown d-inline-block ms-2">
//        <button class="dt-button btn btn-light btn-sm dropdown-toggle"
//          type="button" data-bs-toggle="dropdown" aria-expanded="false"
//          style="font-size: 14px; padding: 6px 12px; height: 40px;">
//          Opciones
//        </button>
//        <ul class="dropdown-menu">
//          <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>
//          <li class="dropdown-submenu">
//            <a class="dropdown-item dropdown-toggle" href="#">Exportar a</a>
//            <ul class="dropdown-menu">
//              <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>
//              <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>
//            </ul>
//          </li>
//        </ul>
//      </div>
//    `);
//
//    // Conectar los enlaces del menú con los botones ocultos
//    $('#exportExcel').on('click', function(e){
//        e.preventDefault();
//        $('#btnExcelHidden').click();
//    });
//
//    $('#exportCsv').on('click', function(e){
//        e.preventDefault();
//        $('#btnCsvHidden').click();
//    });
//
//    /* ======= SCROLL FIJO ======= */
//    $('#scrollBarInner').width($('#tabla_datos').width());
//
//    const tableContainer = $('#tabla_datos').parent()[0];
//    document.addEventListener('keydown', (e) => {
//        if (e.key === 'ArrowRight') tableContainer.scrollLeft += 50;
//        if (e.key === 'ArrowLeft')  tableContainer.scrollLeft -= 50;
//        if (e.key === 'ArrowDown')  tableContainer.scrollTop += 50;
//        if (e.key === 'ArrowUp')    tableContainer.scrollTop -= 50;
//    });
//});  



/* Red de seguridad del refresco: si ajax.reload no confirma a tiempo, se
   recarga la pagina entera. Poner en false para volver a depender solo del
   refresco fino de DataTables. */
var RECARGA_DURA    = true;
var RECARGA_DURA_MS = 2500;

/* Configuracion unica del listado, para no repetirla en cada llamada */
var CONFIG_LISTADO_COMPRAS = {
    tableId: '#tabla_datos',
    ajaxUrl: '../../controladores/compras.php?op=listar',
    exportTitle: 'Productos',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass: 'compra-link',
    linkDataAttr: 'codigo_compra'
};

/* Fecha y hora de los sellos de auditoria, o una raya si no hay dato.

   La raya y no un espacio en blanco: un campo vacio se lee como "todavia no
   cargue esto", y una raya como "no aplica". Las compras viejas no tienen
   sello de alta porque nadie sabe cuando se crearon, y eso hay que poder
   distinguirlo de un error.

   SQL Server devuelve "2026-09-08 19:14:22.000"; se corta el milisegundo y
   se da vuelta la fecha, que es como se escribe aca. */
function fechaHora(valor) {
    if (!valor) { return '—'; }

    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }

    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}

/* Verdadero cuando ya hay una recarga dura de la pagina programada. El
   manejador de errores de DataTables lo consulta para no mostrar un cartel
   que la recarga se va a llevar puesto un segundo despues. */
var _recargaDuraProgramada = false;

/* =========================================================================
   REFRESCO DE LOS COMBOS  (punto 13)
   -------------------------------------------------------------------------
   Los seis <select> del formulario -estado, proveedor, almacen, moneda,
   centro de costo, deposito- los llena PHP una sola vez, cuando arma la
   pagina. Despues son HTML fijo.

   Eso significa que si alguien da de alta un proveedor mientras vos tenes
   Compras abierto, ese proveedor NO aparece por mas que abras y cierres el
   modal: el modal ya esta en la pagina, no se vuelve a pedir. La unica
   salida era recargar con F5, y nada lo explicaba. Parecia que el alta no se
   habia guardado.

   Lo que hace esto: al abrir el modal le pregunta al servidor las firmas de
   los catalogos -UNA consulta- y las compara con las que trajo la pagina. Si
   ninguna cambio, no hace nada mas. Solo pide y rearma el catalogo cuya
   firma cambio.

   O sea que en el uso normal el costo es una consulta chica por apertura, en
   vez de las seis que costaria pedir todos los combos siempre.

   Si la consulta falla no se avisa por pantalla: no se pudo refrescar, pero
   los combos que ya estaban siguen sirviendo. Interrumpir a alguien que
   estaba por cargar una compra, para contarle que no se pudo comprobar si
   habia un proveedor nuevo, es peor que no decir nada. Queda en la consola.
   ========================================================================= */

/* Que combo corresponde a cada catalogo. */
/* 2026-09-20: 'estados' ya no esta. El Estado dejo de ser un combo y pasa a
   ser un texto que escribe el circuito, asi que no hay nada que repintar. */
var COMBOS_CATALOGO = {
    'proveedores':   '#codprov',
    'almacenes':     '#codigo_almacen',
    'monedas':       '#codigo_tipo_de_monedas',
    'centros_costo': '#codigo_centro_costo'
    /* 'depositos' se saco: ese combo ya no existe en el formulario. El
       catalogo sigue en Catalogos.php por si otro modulo lo necesita, pero
       Compras no lo pinta, asi que tampoco hay que refrescarlo. */
};

/* Las firmas vigentes en el navegador. Arrancan con las que embebio PHP al
   armar la pagina y se van actualizando a medida que se refresca. */
var firmasCatalogos = (function () {
    var el = document.getElementById('modalcomp');
    if (!el) { return {}; }
    try {
        return JSON.parse(el.getAttribute('data-firmas-catalogos') || '{}');
    } catch (e) {
        console.error('[Compras] No se pudieron leer las firmas de catalogos:', e);
        return {};
    }
})();

/* Vuelve a armar un <select> conservando lo que el usuario tenia elegido.

   Lo del valor elegido no es un detalle: esto puede correr con el modal
   abierto en una edicion. Si el valor sigue existiendo se repone; si lo
   dieron de baja, el combo queda en el placeholder y el required obliga a
   elegir de nuevo, que es lo correcto -no se puede guardar apuntando a algo
   que ya no esta-. */
function repintarCombo(selector, opciones) {
    var $sel = $(selector);
    if (!$sel.length) { return; }

    var elegido     = $sel.val();
    var $placeholder = $sel.find('option[disabled]').first().clone();

    $sel.empty();
    if ($placeholder.length) { $sel.append($placeholder); }

    if (!opciones || !opciones.length) {
        $sel.append($('<option>', { disabled: true, text: '(no hay opciones cargadas)' }));
        return;
    }

    opciones.forEach(function (o) {
        /* $('<option>', {text: ...}) escapa el texto solo. Con .append de una
           cadena armada a mano, un nombre de proveedor con < o > se
           interpretaria como HTML. */
        $sel.append($('<option>', { value: o.id, text: o.texto }));
    });

    if (elegido !== null && elegido !== '' && $sel.find('option[value="' + String(elegido).replace(/"/g, '\\"') + '"]').length) {
        $sel.val(elegido);
    }
}

function refrescarCatalogosSiCambiaron() {

    $.ajax({
        url: '../../controladores/catalogos.php?op=firmas',
        type: 'get',
        dataType: 'json'
    })
    .done(function (resp) {
        if (!resp || !resp.firmas) { return; }

        var cambiados = [];
        for (var nombre in resp.firmas) {
            if (firmasCatalogos[nombre] !== resp.firmas[nombre]) {
                cambiados.push(nombre);
            }
        }

        if (!cambiados.length) { return; }

        console.log('[Compras] Catalogos que cambiaron, se vuelven a pedir:', cambiados.join(', '));

        cambiados.forEach(function (nombre) {
            if (!COMBOS_CATALOGO[nombre]) { return; }

            $.ajax({
                url: '../../controladores/catalogos.php?op=opciones&catalogo=' + encodeURIComponent(nombre),
                type: 'get',
                dataType: 'json'
            })
            .done(function (r) {
                if (!r || !r.opciones) { return; }
                repintarCombo(COMBOS_CATALOGO[nombre], r.opciones);
                firmasCatalogos[nombre] = resp.firmas[nombre];
            })
            .fail(function (xhr) {
                console.error('[Compras] No se pudo refrescar el catalogo ' + nombre + ':', xhr.status);
            });
        });
    })
    .fail(function (xhr) {
        /* En silencio para el usuario, a proposito: ver el encabezado. */
        console.error('[Compras] No se pudieron comprobar los catalogos:', xhr.status);
    });
}

/* En 'show', no en 'shown': arranca cuando el modal empieza a aparecer, asi
   la consulta viaja mientras corre la animacion y no se ve ningun salto. */
$(document).on('show.bs.modal', '#modalcomp', refrescarCatalogosSiCambiaron);


/* =========================================================================
   PESTANAS DEL MODAL

   Cada boton dice en data-panel que seccion muestra. Se ocultan todas y se
   muestra la elegida, en vez de tener un if por pestana: agregar una tercera
   -Costos, Adjuntos, lo que sea- es agregar el boton y la seccion, sin tocar
   este codigo.

   Delegado en document y no en los botones: el modal se destruye y se rehace,
   asi que un listener atado a los botones se perderia.
   ========================================================================= */
$(document).on('click', '.tab-compras', function () {
    var $boton = $(this);

    $('.tab-compras').removeClass('activa');
    $boton.addClass('activa');

    $('.tab-compras').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $('#' + $boton.data('panel')).show();
});

/* Al abrir el modal siempre se vuelve a la primera pestana. Sin esto, quien
   dejo abierta Auditoria y despues abre otra compra, la ve en Auditoria: el
   formulario parece vacio porque los campos estan en la pestana de al lado. */
$(document).on('show.bs.modal', '#modalcomp', function () {
    $('.tab-compras').first().trigger('click');
});


$(document).ready(function(){

    /* =====================================================================
       ERRORES DE DATATABLES

       Estaba en 'none'. Se habia puesto asi para que DataTables no tirara su
       alert() bloqueante, y eso estaba bien; el problema es que 'none' no es
       "manejar el error", es "callarlo".

       Lo que paso: el endpoint del filtro empezo a devolver un fatal de PHP
       (HTML) en vez de JSON. DataTables no pudo parsear la respuesta, con
       errMode en 'none' no dijo nada, y se quedo mostrando las filas que ya
       tenia. O sea: el usuario aplicaba un filtro, veia la lista COMPLETA y
       creia que ese era el resultado del filtro. Un filtro que miente es peor
       que uno que falla, porque nadie lo va a reportar.

       Ahora el detalle tecnico va a la consola -no a la pantalla, no le sirve
       a quien lo lee y de paso cuenta como esta hecho el sistema- y el usuario
       recibe un aviso claro. Con Swal, que no bloquea la pagina como alert().
       ===================================================================== */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {

        console.error('[DataTables] ' + message);

        /* recargarListadoCompras() ya tiene su propia red de seguridad: si el
           refresco no responde, recarga la pagina entera. En ese caso el
           cartel aparaceria un instante y desapareceria con la recarga. */
        if (_recargaDuraProgramada) { return; }

        if (typeof Swal === 'undefined') { return; }

        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar, '
                + 'asi que lo que ves en pantalla puede no estar actualizado. '
                + 'Volve a intentar; si sigue igual, avisale al administrador.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO_COMPRAS);
});

/* =========================================================================
   REFRESCO DEL LISTADO
   -------------------------------------------------------------------------
   Antes se volvia a llamar initTablaDatos() en cada cierre de modal. Eso
   destruia y reconstruia la tabla, pero ademas volvia a hacer el append del
   menu "Opciones" (se duplicaba en cada cierre) y anadia otro listener de
   'keydown' al document. Con ajax.reload() se recargan solo los datos,
   conservando scroll y sin duplicar nada.
   ========================================================================= */
var _timerRecargaCompras = null;

function recargarListadoCompras() {
    // Pequeno debounce: 'hide', 'hidden' y guardar() pueden pedirlo casi a la vez
    clearTimeout(_timerRecargaCompras);
    _timerRecargaCompras = setTimeout(function () {

        /* ---------------------------------------------------------------
           GARANTIA: el listado se actualiza SI O SI.

           Se intenta primero el refresco fino (ajax.reload, conserva scroll
           y no parpadea). Si en RECARGA_DURA_MS nadie confirmo que la tabla
           se repinto, se recarga la pagina entera. Es menos elegante, pero
           cumple el requisito pase lo que pase con DataTables.

           Para desactivar la red de seguridad: RECARGA_DURA = false.
           --------------------------------------------------------------- */
        var confirmado = false;
        var vigilante  = null;

        function programarRecargaDura() {
            if (!RECARGA_DURA) { return; }
            _recargaDuraProgramada = true;
            vigilante = setTimeout(function () {
                if (confirmado) { return; }
                location.reload();
            }, RECARGA_DURA_MS);
        }

        function confirmar(motivo) {
            confirmado = true;
            _recargaDuraProgramada = false;
            clearTimeout(vigilante);
        }

        if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
            initTablaDatos(CONFIG_LISTADO_COMPRAS);
            return;
        }

        var t = $('#tabla_datos').DataTable();

        programarRecargaDura();

        try {
            t.ajax.reload(function () {
                confirmar('callback de ajax.reload');
            }, false);
        } catch (err) {
            /* Si el reload falla (errMode esta en 'none', asi que si no lo
               atrapamos aqui no se entera nadie) se rehace la tabla entera. */
            console.error('[Compras] ajax.reload fallo:', err);
            clearTimeout(vigilante);
            if (RECARGA_DURA) { location.reload(); return; }
            try { t.clear().destroy(); } catch (e2) { /* ya estaba rota */ }
            initTablaDatos(CONFIG_LISTADO_COMPRAS);
        }

    }, 120);
}

/* Fallo al cargar una compra: se avisa por los DOS canales, siempre.

   - consola: el detalle tecnico, para diagnosticar.
   - pantalla: una frase que le sirva a quien esta usando el sistema.

   Why: antes el popup estaba detras de `if (DEBUG_COMPRAS)` y la constante
   quedo en false. Resultado: si fallaba la carga, el modal se abria en blanco
   y el usuario no recibia ningun aviso. Creia que la compra estaba vacia. Los
   textos tampoco ayudaban, porque estaban escritos para el programador
   ("La respuesta no trae la cabecera", "Mira la consola (F12)").

   El detalle tecnico NUNCA va a la pantalla: no le dice nada a quien lo lee y
   de paso expone como esta hecho el sistema. Y el aviso al usuario ya no
   depende de ninguna constante: si algo fallo, se entera. */
function errorCompra(codigo, mensajeTecnico, mensajeUsuario) {
    /* Desde la notificacion llega {codigo: 21} y no el numero de OC. */
    var etiqueta = (codigo && typeof codigo === 'object') ? ('codigo ' + codigo.codigo) : codigo;

    console.error('[Compras ' + etiqueta + '] ' + mensajeTecnico);

    Swal.fire({
        title: 'Compra ' + etiqueta,
        text: mensajeUsuario || 'No se pudo cargar la compra. Volve a intentar en unos segundos.',
        icon: 'error'
    });
}

/* Carga una compra en el modal. Se ejecuta SIEMPRE con el modal ya visible,
   porque el DataTable del detalle solo existe despues de 'shown.bs.modal'. */
function cargarCompraEnModal(codigo) {

    var tablaDet = tablaCompras();
    if (!tablaDet) {
        console.error('DataTable #tabla_datos_compras no inicializado');
        errorCompra(codigo,
            'La tabla de detalle todavia no esta lista (DataTable no inicializado).',
            'No se pudo abrir la compra. Cerra esta ventana y volve a intentar.');
        return;
    }

    // Limpia la fila vacia y cualquier resto de la compra anterior
    tablaDet.clear().draw();
    filaIndexCompras = 0;
    /* Los borrados pendientes son de la compra anterior: si no se limpian, al
       abrir otra compra se mandarian ids ajenos. El DELETE del servidor filtra
       por codigo_compras igual, pero mejor no mandarlos. */
    detallesEliminados = [];
    $('#comp_form').removeClass('validado');

    /* Se abre por NUMERO de OC -lo que manda el enlace de la grilla- o por el
       CODIGO interno, que es lo que trae la notificacion: {codigo: 21}. El
       controlador traduce el codigo a numero y sigue el mismo camino. */
    var parametros = (codigo && typeof codigo === 'object')
        ? { codigo_compras: codigo.codigo }
        : { codigo_compra: codigo };

    $.post("../../controladores/compras.php?op=buscar_2", parametros)
        .done(function (data) {

            var crudo = data;

            if (typeof data === 'string') {
                if ($.trim(data) === '') {
                    console.error('buscar_2 devolvio una respuesta vacia para', codigo);
                    errorCompra(codigo,
                        'buscar_2 devolvio una respuesta vacia.',
                        'No se pudo cargar la compra. Volve a intentar en unos segundos.');
                    return;
                }
                try {
                    data = JSON.parse(data);
                } catch (err) {
                    console.error('Respuesta no valida de buscar_2:', crudo);
                    errorCompra(codigo,
                        'buscar_2 no devolvio JSON. Respuesta cruda en la consola.',
                        'No se pudo cargar la compra. Volve a intentar en unos segundos.');
                    return;
                }
            }

            if (data && data.error) {
                console.error('buscar_2:', data.error, data.detalle || '');
                /* data.error ya viene redactado para el usuario desde el
                   controlador; data.detalle es el error crudo de SQL Server y
                   se queda en la consola. */
                errorCompra(codigo,
                    data.error + (data.detalle ? ' | ' + data.detalle : ''),
                    data.error);
                return;
            }

            if (!data || data.codigo_compras === undefined || data.codigo_compras === null) {
                console.error('buscar_2 respuesta inesperada:', crudo);
                errorCompra(codigo,
                    'buscar_2 respondio sin cabecera (falta codigo_compras). Respuesta cruda en la consola.',
                    'No se encontraron los datos de esta compra.');
                return;
            }

            // ---- Cabecera ----
            $('#codigo_compras').val(data.codigo_compras);
            actualizarBotonEliminar();
            $('#fecha').val(data.fecha);
            $('#codigo_almacen').val(data.codigo_almacen);
            $('#total_compras').val(data.total_compras);
            $('#codigo_tipo_de_monedas').val(data.codigo_tipo_de_monedas);

            /* Auditoria. Son <input disabled>, asi que se escriben con
               .val(). Nadie los manda al servidor: no tienen name. */
            $('#aud_fecha_alta').val(fechaHora(data.fecha_alta));
            $('#aud_creada_por').val(data.creado_por || data.creada_por || data.nomusu || '—');
            $('#aud_fecha_modificacion').val(fechaHora(data.fecha_modificacion));
            $('#aud_modificada_por').val(data.modificado_por || data.modificada_por || '—');
            $('#aud_fecha_baja').val(fechaHora(data.fecha_baja));
            $('#codprov').val(data.codprov);
            $('#codigo_centro_costo').val(data.codigo_centro_costo);
            marcarPreciosConIva(String(data.precios_con_iva) === '1');
            /* El estado es texto de solo lectura: se muestra el NOMBRE que
               devuelve el procedimiento, no el codigo. */
            $('#estado_txt').val(data.nomesta || '—');

            /* El circuito de aprobacion: estado, historial y botones. Tiene
               que ir DESPUES de escribir #codigo_compras, porque los botones
               lo leen para saber si hay una compra abierta. */
            _numeroOcAbierta = data.numero_oc || null;
            pintarAprobacionesCompra(data);

            /* Si esta orden salio de una solicitud, se dice. Es el unico
               lugar donde se ve el vinculo entre los dos documentos. */
            if (data.numero_sc_origen) {
                $('#codigo_solicitud').val(data.codigo_solicitud || '');
                $('#aviso_origen_sc')
                    .text('Generada desde la solicitud ' + data.numero_sc_origen + '.')
                    .show();
            } else {
                $('#codigo_solicitud').val('');
                $('#aviso_origen_sc').hide().text('');
            }

            // ---- Detalle ----
            // Soporta la respuesta nueva (data.detalles = []) y la vieja (campos planos)
            var detalles = data.detalles;
            if (!detalles || !detalles.length) {
                detalles = data.codigo_producto ? [data] : [];
            }

            detalles.forEach(function (d) {
                // row.add() en lugar de $('tbody').append():
                // asi DataTables conoce la fila y no la borra en el proximo draw()
                tablaDet.row.add(filaCompra(d));
            });

            tablaDet.draw(false);
            estilosTablaCompras();
            tablaDet.columns.adjust().draw(false);

            /* Red de seguridad: si el SP no trajo el nombre del producto, la
               columna Producto queda vacia (ver la lista de claves que prueba
               buscar_2). Se pide el nombre a op=buscar, que es el mismo
               endpoint que usa el grid cuando escribis un codigo a mano.
               Se agrupa por codigo: si el mismo producto aparece en varias
               filas se pide UNA sola vez y se rellenan todas. */
            var pendientes = {};   // codigo -> [inputs de producto vacios]

            $(tablaDet.rows().nodes()).each(function () {
                var $fila     = $(this);
                var $producto = $fila.find('input.producto');
                var cod       = $.trim($fila.find('input.codigo').val() || '');

                if (cod === '' || $.trim($producto.val() || '') !== '') { return; }

                if (!pendientes[cod]) { pendientes[cod] = []; }
                pendientes[cod].push($producto);
            });

            Object.keys(pendientes).forEach(function (cod) {
                $.post("../../controladores/compras.php?op=buscar", { codigo_producto: cod })
                    .done(function (resp) {
                        if (typeof resp === 'string') {
                            try { resp = JSON.parse(resp); } catch (err) { return; }
                        }
                        if (!resp) { return; }

                        var nombre = resp.nombre || resp.nombre_producto || resp.producto || resp.descripcion;
                        if (!nombre) { return; }

                        pendientes[cod].forEach(function ($input) { $input.val(nombre); });
                    });
            });
        })
        .fail(function (jqXHR, textStatus, errorThrown) {
            console.error("Error AJAX buscar_2:", textStatus, errorThrown, jqXHR.responseText);
            /* La sesion vencida es el caso mas comun y tiene arreglo concreto:
               conviene decirlo, no esconderlo bajo "error de comunicacion". */
            var avisoUsuario = (jqXHR.status === 401)
                ? 'Tu sesion expiro. Volve a iniciar sesion.'
                : 'Se perdio la conexion con el servidor. Revisa tu conexion y volve a intentar.';

            errorCompra(codigo,
                'Fallo la peticion a buscar_2: ' + jqXHR.status + ' ' + textStatus + ' ' + errorThrown,
                avisoUsuario);
        });
}

// Delegacion en document: #tabla_datos se destruye y se vuelve a crear,
// por eso el handler no puede colgar del elemento directamente.
$(document).on('click', '#tabla_datos .compra-link', function (e) {
    e.preventDefault();

    var $link = $(this);

    // 1) data-id (lo que genera initTablaDatos en Clases/Listar.js)
    var codigo = $link.data('id');

    // 2) si viniera vacio o "undefined", usar el texto de la celda:
    //    el codigo de compra es justamente el contenido de la primera columna
    if (codigo === undefined || codigo === null || codigo === '' || codigo === 'undefined') {
        codigo = $link.text();
    }

    codigo = $.trim(String(codigo));

    // 3) ultimo recurso: no mandar nada al servidor.
    //    Antes se enviaba 'undefined' y el SP reventaba con
    //    "Error al convertir el tipo de datos nvarchar a int".
    if (codigo === '' || codigo === 'undefined') {
        console.error('No se pudo determinar el codigo de compra del enlace', $link[0]);
        Swal.fire({
            title: 'Compras',
            text: 'No se pudo determinar el código de la compra seleccionada.',
            icon: 'warning'
        });
        return;
    }

    $('#lbltitulo').html('Editar Registro');

    abrirModalCompra(function () {
        cargarCompraEnModal(codigo);
    });
});

/* Muestra el boton Eliminar solo cuando hay una compra abierta.

   En un alta no hay nada que borrar, y un boton rojo visible sobre un
   formulario vacio invita a apretarlo. Se llama en los dos momentos en que
   #codigo_compras cambia: al limpiar el formulario y al cargar una compra.
   No alcanza con hacerlo al abrir el modal, porque los datos llegan despues,
   por ajax. */
function actualizarBotonEliminar() {
    var hay = $.trim(String($('#codigo_compras').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}

/* =========================================================================
   ELIMINAR UNA COMPRA

   El boton vive en el PIE DEL FORMULARIO, al lado de Guardar, no en una
   columna de la grilla: se borra la compra que se esta mirando, despues de
   haberla abierto y visto.

   El endpoint no existia: el "case eliminar" del controlador llamaba a
   eliminar_ciu(), que ejecuta EliminarCiudad y hace DELETE FROM ciudad. Ver
   el comentario en controladores/compras.php.

   El codigo sale de #codigo_compras, que es el campo readonly que se llena
   al abrir la compra. Si esta vacio es un alta -no hay nada que borrar- y
   por eso mostrarEliminarCompra() esconde el boton en ese caso.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_compras').val() || ''));
    if (codigo === '') {
        console.error('[Compras] Eliminar sin codigo de compra cargado.');
        return;
    }

    Swal.fire({
        title: 'Eliminar',
        text: '¿Desea eliminar la compra N° ' + codigo + '?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, eliminar',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/compras.php?op=eliminar',
            type: 'post',

            /* El token viaja tambien en el borrado: es una escritura, y el
               servidor la rechaza sin el. Se lee del hidden del formulario,
               que esta en la pagina aunque el modal nunca se haya abierto. */
            data: {
                codigo_compra: codigo,
                csrf: $('#comp_form input[name=csrf]').val()
            },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({
                    title: 'Compras',
                    text: (data && data.error) ? data.error : 'No se pudo eliminar.',
                    icon: 'error'
                });
                return;
            }

            /* El refresco va DESPUES de la confirmacion, no antes.

               Es el mismo error que tenia Marcas: mandar el borrado y
               recargar en la linea siguiente sin esperar respuesta. Como el
               refresco solia ganar la carrera, la fila borrada seguia
               apareciendo y el cartel de exito salia igual aunque el borrado
               hubiera fallado. */
            $('#modalcomp').modal('hide');
            recargarListadoCompras();
            Swal.fire({ title: 'Compras', text: 'Registro eliminado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar la compra.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Compras] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Compras', text: msg, icon: 'error' });
        });
    });
});


$(document).ready(function () {

    /* Este listener se registra DESPUES del que crea el DataTable del detalle
       (el de mas arriba, tambien dentro de un $(document).ready), asi que
       cuando se ejecuta la accion pendiente la tabla ya existe. */
    $('#modalcomp').on('shown.bs.modal', function () {
        var accion = accionModalPendiente;
        accionModalPendiente = null;
        if (typeof accion === 'function') {
            accion();
        }
    });

    /* Al cerrar el modal: limpiar todo y refrescar el listado SIEMPRE,
       sin importar como se haya cerrado (guardar, X, Esc o click fuera).

       Se engancha 'hide' Y 'hidden': si por lo que sea 'hidden' no llega
       (transicion interrumpida, otro script que quita la clase a mano), el
       refresco igual ocurre. El debounce de recargarListadoCompras() hace
       que las dos llamadas terminen en una sola peticion.

       La limpieza va en su propio try: antes, si limpiarFormularioCompras()
       lanzaba, la linea del refresco no llegaba a ejecutarse nunca y el
       listado se quedaba viejo sin ninguna senal de error. */
    $('#modalcomp').on('hide.bs.modal', function () {
        // Solo pide el refresco. La limpieza va en 'hidden' para no ver como
        // el modal se vacia durante la animacion de cierre.
        recargarListadoCompras();
    });

    $('#modalcomp').on('hidden.bs.modal', function () {

        accionModalPendiente = null;

        try {
            limpiarFormularioCompras();
        } catch (err) {
            console.error('[Compras] limpiarFormularioCompras fallo:', err);
        }

        recargarListadoCompras();
    });
});
//    function editar(codigo_compra){
//        
//    $.post("../../controladores/compras.php?op=buscar_2",{codigo_compra:codigo_compra},function(data){
//        data=JSON.parse(data);
//   $('#codigo_compras').val(data.codigo_compras);
//$('#fecha').val(data.fecha);
//$('#codigo_almacen').val(data.codigo_almacen);
//$('#nombre_almacen').val(data.nombre_almacen);
//$('#nomusu').val(data.nomusu);
//$('#total_compras').val(data.total_compras);
//$('#codigo_tipo_de_monedas').val(data.codigo_tipo_de_monedas);
//$('#nombre_tipo_de_monedas').val(data.nombre_tipo_de_monedas);
//$('#coddep').val(data.coddep);
//$('#nomdep').val(data.nomdep);
//$('#codprov').val(data.codprov);
//$('#nomprov').val(data.nomprov);
//$('#codigo_centro_costo').val(data.codigo_centro_costo);
//$('#nombre_centro_costo').val(data.nombre_centro_costo);
// let nuevaFila = `
//        <tr>
//            <td><input type="text" class="codigo" value="${data.codigo_producto}" /></td>
//            <td><input type="text" class="producto" value="${data.nombre}" /></td>
//            <td><input type="number" class="cantidad" value="${data.cantidad}" /></td>
//            <td><input type="number" class="precio" value="${data.precio}" /></td>
//            <td><input type="text" class="total" value="${data.valor_total}" readonly /></td>
//        </tr>
//    `;
//    $('#tabla_datos_compras tbody').append(nuevaFila);
//    });
////    $('#lbltitulo').html('Editar Registro');
//    /* TODO: Mostrar Modal */
//  
//    $('#modalalma').modal('show');
//    $(document).ready(function(){
//    $.fn.dataTable.ext.errMode = 'none';
//    initTablaDatos({
//        tableId: '#tabla_datos',
//        ajaxUrl: '../../controladores/compras.php?op=listar',
//        exportTitle: 'Productos',
//        linkColumnIndex: 1,   // la 0 es la columna de seleccion
//        linkClass: 'compra-link',
//        linkDataAttr: 'codigo_compra'
//    });
//});
//}


/* =========================================================================
   LA PESTANA AUDITORIA, SOLO CUANDO HAY ALGO QUE AUDITAR

   En un alta los cinco campos salen vacios: son los sellos de lo que paso, y
   todavia no paso nada. Mostrar una solapa que solo tiene rayas invita a
   entrar a buscar algo que no existe.

   Se oculta la PESTANA, no los campos: si se ocultaran solo los campos
   quedaria una solapa vacia, que es peor.

   Se engancha a los mismos dos eventos que el boton Eliminar, y por el mismo
   motivo: al abrir para editar, los datos llegan despues por ajax.
   ========================================================================= */
function actualizarPestanaAuditoria() {
    var hay = $.trim(String($('#codigo_compras').val() || '')) !== '';
    var $tab = $('#nav_compras [data-panel="bloque_auditoria"]');
    $tab.toggle(hay);
    /* Si estabas parado en Auditoria y abris un alta, la pestana desaparece:
       hay que volver a la primera o el formulario se ve vacio. */
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_compras .tab-compras').first().trigger('click');
    }
}
$(document).on('shown.bs.modal', '#modalcomp', actualizarPestanaAuditoria);
$(document).ajaxComplete(actualizarPestanaAuditoria);
$(document).on('click', '#btnnuevo', function () {
    setTimeout(actualizarPestanaAuditoria, 0);
});


/* =========================================================================
   ENTRAR DESDE UNA SOLICITUD DE COMPRA APROBADA

   El boton "Generar orden de compra" de una SC aprobada trae aca con
   ?desde_solicitud=<codigo interno>. Esto abre el modal en ALTA y lo carga
   con lo que la solicitud si sabe:

     - los productos y las cantidades, linea por linea;
     - el sector de la solicitud como almacen;
     - la fecha de hoy.

   Lo que la solicitud NO sabe queda vacio a proposito y lo pone el
   comprador: proveedor, moneda, centro de costo y los precios. Una solicitud
   dice QUE se necesita, no a quien se le compra ni a cuanto.

   Va el CODIGO interno y no el numero: el codigo es la clave real y el
   endpoint de solicitudes ya sabe traducirlo. Es el mismo criterio que usa
   el enlace de las notificaciones.

   El parametro se borra de la barra de direcciones con replaceState apenas
   se usa: si no, un F5 volveria a abrir el alta encima de lo que el usuario
   estuviera haciendo.
   ========================================================================= */
function precargarDesdeSolicitud(codigoSolicitud) {

    $.post('../../controladores/solicitudes.php?op=buscar_2',
           { codigo_solicitud: codigoSolicitud })

        .done(function (crudo) {

            var data;
            try {
                data = (typeof crudo === 'string') ? JSON.parse(crudo) : crudo;
            } catch (e) {
                console.error('[Compras] buscar_2 de la solicitud no es JSON:', crudo);
                Swal.fire({ title: 'No se pudo leer la solicitud',
                            text: 'El servidor contesto algo que no se pudo interpretar.',
                            icon: 'error' });
                return;
            }

            if (!data || data.error) {
                Swal.fire({ title: 'No se pudo leer la solicitud',
                            text: (data && data.error) ? data.error : 'No se encontraron sus datos.',
                            icon: 'error' });
                return;
            }

            /* La comprobacion de verdad esta en el procedimiento; esta es
               para no hacerle cargar media orden a alguien que despues no va
               a poder guardarla. */
            if (data.estado_aprobacion !== 'APROBADA') {
                Swal.fire({ title: 'Esa solicitud todavia no esta aprobada',
                            text: 'Solo una solicitud aprobada puede generar una orden de compra.',
                            icon: 'info' });
                return;
            }

            limpiarFormularioCompras();
            $('#lbltitulo').html('Nueva Orden desde ' + (data.numero_sc || 'la solicitud'));

            $('#codigo_solicitud').val(data.codigo_solicitud);
            $('#aviso_origen_sc')
                .text('Generando la orden a partir de la solicitud ' + (data.numero_sc || '') +
                      '. Complete proveedor, moneda, centro de costo y los precios.')
                .show();

            /* El sector de la solicitud es el almacen de la compra. Si ese
               almacen fue dado de baja, el combo se queda en el placeholder y
               el required obliga a elegir otro, que es lo correcto. */
            if (data.codigo_almacen) { $('#codigo_almacen').val(data.codigo_almacen); }

            var lineas = data.detalles || [];

            abrirModalCompra(function () {
                var t = tablaCompras();
                if (!t) { return; }

                t.clear();
                filaIndexCompras = 0;

                if (!lineas.length) {
                    t.row.add(filaCompra());
                } else {
                    lineas.forEach(function (d) {
                        /* codigo_detalle_compra va vacio A PROPOSITO: estas
                           lineas son NUEVAS en Detalles_Compras. Mandar el
                           id de la linea de la SOLICITUD haria que el
                           procedimiento intente actualizar una linea de
                           compra que no existe. El precio tambien va vacio:
                           lo pone el comprador. */
                        t.row.add(filaCompra({
                            codigo_producto: d.codigo_producto,
                            nombre_producto: d.nombre_producto,
                            cantidad:        d.cantidad
                        }));
                    });
                }

                t.draw(false);
                estilosTablaCompras();
                t.columns.adjust().draw(false);
            });
        })

        .fail(function (xhr) {
            console.error('[Compras] buscar_2 de la solicitud fallo:', xhr.status, xhr.responseText);
            Swal.fire({ title: 'No se pudo leer la solicitud',
                        text: 'No se pudo consultar la solicitud de origen. Volve a intentar.',
                        icon: 'error' });
        });
}

$(document).ready(function () {

    var params = new URLSearchParams(window.location.search);
    var desde  = params.get('desde_solicitud');

    if (!desde || !/^\d+$/.test(desde)) { return; }

    try {
        params.delete('desde_solicitud');
        var limpia = window.location.pathname +
                     (params.toString() ? '?' + params.toString() : '');
        window.history.replaceState({}, '', limpia);
    } catch (e) {
        console.error('[Compras] no se pudo limpiar la URL:', e);
    }

    precargarDesdeSolicitud(desde);
});


/* =========================================================================
   CIRCUITO DE APROBACION DE LA ORDEN DE COMPRA

   Copia de lo que ya funciona en vistas/Solicitud_de_Compras. El circuito es
   el MISMO -dbo.Aprobaciones distingue los dos documentos por (origen,
   codigo_origen)- y los niveles tambien: dbo.Niveles_Aprobacion es una sola
   lista, Jefe de Area y despues Gerencia.

   Marco lo eligio asi el 2026-09-20, sabiendo que una orden nacida de una
   solicitud ya aprobada vuelve a recorrer esos mismos dos niveles. Si algun
   dia la orden necesita su propio circuito -por monto, por ejemplo-, lo que
   cambia es la base; esto sigue igual.
   ========================================================================= */

/* SweetAlert colgado DENTRO del modal.

   El modal de Bootstrap tiene un atrapa-foco: mientras esta abierto, todo lo
   que reciba el foco FUERA del modal se lo devuelve al instante. SweetAlert2
   se cuelga de <body> por defecto, asi que el input de un prompt recibia el
   foco y lo perdia en el mismo tick: no se podia escribir el motivo del
   rechazo. Con target apuntando al modal, el foco nunca sale.

   Es el mismo helper que funciones_solicitudes.js, apuntando a #modalcomp. */
function swalEnModalCompra(opciones) {
    var modal = document.getElementById('modalcomp');
    var conf  = $.extend({}, opciones);

    if (modal) { conf.target = modal; }

    var didOpenOriginal = conf.didOpen;

    conf.didOpen = function (popup) {
        var input = Swal.getInput();
        if (input) { input.focus(); }
        if (typeof didOpenOriginal === 'function') { didOpenOriginal(popup); }
    };

    return Swal.fire(conf);
}

var ETIQUETA_ESTADO_COMPRA = {
    'BORRADOR':      { texto: 'En borrador, todavia no se envio', clase: 'tw-text-gray-600' },
    'EN_APROBACION': { texto: 'Esperando aprobacion',             clase: 'tw-text-blue-600' },
    'APROBADA':      { texto: 'Aprobada',                         clase: 'tw-text-green-700' },
    'RECHAZADA':     { texto: 'Rechazada',                        clase: 'tw-text-red-700' }
};

/* Lo ultimo que dijo el servidor sobre el circuito de esta compra. Lo usan
   los botones, que se dibujan despues de que llega la respuesta. */
var _circuitoCompra = null;

function pintarAprobacionesCompra(data) {

    _circuitoCompra = data;

    var $cuerpo = $('#tabla_aprobaciones tbody');
    var $estado = $('#aprob_estado');

    $cuerpo.empty();
    $estado.empty();

    if (!data) { actualizarBotonesAprobacionCompra(); return; }

    var e = ETIQUETA_ESTADO_COMPRA[data.estado_aprobacion] || ETIQUETA_ESTADO_COMPRA['BORRADOR'];
    var texto = e.texto;

    if (data.estado_aprobacion === 'EN_APROBACION' && data.nivel_actual) {
        texto += ' en el nivel ' + data.nivel_actual;
    }

    $estado.append($('<span>', { 'class': 'tw-font-semibold ' + e.clase, text: texto }));

    /* POR QUE NO APARECE NINGUN BOTON.

       Un boton que no esta no explica nada, y en borrador es el caso normal:
       el que mira no es el dueño, o la orden todavia no tiene productos. Sin
       este aviso la pantalla se ve igual en los dos casos y parece rota.

       Se dice solo cuando el boton Enviar NO va a aparecer. */
    var enBorrador = (data.estado_aprobacion === 'BORRADOR' || data.estado_aprobacion === 'RECHAZADA');
    var sinLineas  = !data.detalles || data.detalles.length === 0;

    if (enBorrador && data.es_mia !== true) {
        $estado.append($('<div>', {
            'class': 'tw-mt-2 tw-text-sm tw-text-gray-600 dark:tw-text-gray-400',
            text: 'La envia a aprobacion quien la creo'
                  + (data.creado_por ? ' (' + data.creado_por + ').' : '.')
        }));
    } else if (enBorrador && sinLineas) {
        $estado.append($('<div>', {
            'class': 'tw-mt-2 tw-text-sm tw-text-gray-600 dark:tw-text-gray-400',
            text: 'Carga al menos un producto: una orden sin detalle no se puede enviar a aprobacion.'
        }));
    }

    /* La recepcion de la mercaderia, una vez aprobada. Se muestra aca y no
       en una pestaña aparte: es la continuacion del mismo circuito. */
    if (data.estado_aprobacion === 'APROBADA' && data.estado_recepcion) {
        var textoRec = data.estado_recepcion === 'RECIBIDA' ? 'Mercadería recibida completa.'
                     : data.estado_recepcion === 'PARCIAL'  ? 'Mercadería recibida en parte: falta que llegue el resto.'
                     : 'Todavía no llegó la mercadería.';

        var $rec = $('<div>', { 'class': 'tw-mt-2 tw-text-sm tw-text-gray-700 dark:tw-text-gray-300' })
            .append($('<div>', { 'class': 'tw-font-semibold', text: textoRec }));

        (data.recepciones || []).forEach(function (r) {
            $rec.append($('<div>', { text: r.numero_rm + ' - ' + fechaHora(r.fecha)
                + ' - ' + (r.unidades || 0) + ' unidades en ' + (r.nombre_almacen || '—')
                + (r.numero_remito ? ' - remito ' + r.numero_remito : '') }));
        });

        $estado.append($rec);
    }

    var filas = data.aprobaciones || [];

    if (!filas.length) {
        $cuerpo.append($('<tr>').append($('<td>', {
            colspan: 6, 'class': 'text-muted',
            text: 'Todavia no paso por ningun nivel.'
        })));
        actualizarBotonesAprobacionCompra();
        return;
    }

    /* El intento mas alto es el que vale; los anteriores son los reenvios.
       El procedimiento ya los devuelve ordenados por intento descendente. */
    var intentoActual = filas[0].intento;

    filas.forEach(function (f) {
        var $tr = $('<tr>');

        /* Las filas de un intento viejo van en gris: son historial de un
           circuito que se corto, no lo que esta pasando ahora. */
        if (f.intento !== intentoActual) { $tr.addClass('text-muted'); }

        $tr.append($('<td>', { text: f.nivel + (f.intento !== intentoActual ? ' (intento ' + f.intento + ')' : '') }));
        $tr.append($('<td>', { text: f.nomrol || '' }));

        var color = f.resultado === 'APROBADA'  ? 'tw-text-green-700'
                  : f.resultado === 'RECHAZADA' ? 'tw-text-red-700'
                  : 'tw-text-gray-500';
        $tr.append($('<td>').append($('<span>', { 'class': 'tw-font-semibold ' + color, text: f.resultado })));

        $tr.append($('<td>', { text: f.respondio || '—' }));
        $tr.append($('<td>', { text: fechaHora(f.fecha_respuesta) }));
        $tr.append($('<td>', { text: f.comentario || '' }));

        $cuerpo.append($tr);
    });

    actualizarBotonesAprobacionCompra();
}

function actualizarBotonesAprobacionCompra() {
    var d = _circuitoCompra;

    if (!d || !d.codigo_compras) {
        $('#btnenviar, #btnaprobar, #btnrechazar, #btngenerarRM').hide();
        return;
    }

    /* "Generar recepción": orden APROBADA, con algo todavia por llegar, y
       quien mira tiene Guardar sobre la pantalla de Recepcion. Las tres cosas
       las decide el servidor. */
    $('#btngenerarRM').toggle(d.estado_aprobacion === 'APROBADA'
                              && d.estado_recepcion !== 'RECIBIDA'
                              && d.puede_recibir === true);

    /* Sin productos no se puede enviar: EnviarAprobacion lo rechaza con
       "El documento no tiene ningun producto cargado". Mejor no ofrecer el
       boton que dejarlo fallar; el motivo se explica en la pestaña. */
    var tieneLineas = !!(d.detalles && d.detalles.length);

    var puedeEnviar = d.es_mia === true && tieneLineas &&
        (d.estado_aprobacion === 'BORRADOR' || d.estado_aprobacion === 'RECHAZADA');

    $('#btnenviar').toggle(puedeEnviar);
    $('#btnaprobar').toggle(d.puede_responder === true);
    $('#btnrechazar').toggle(d.puede_responder === true);

    /* POR QUE NO ESTA EL BOTON.

       Antes los botones simplemente no aparecian y no habia forma de saber
       si era un permiso, un bug, o que la compra ya estaba aprobada. El
       servidor manda el motivo en motivo_respuesta; aca solo se muestra.

       Se escribe donde iban los botones, que es donde la persona esta
       mirando cuando se pregunta por que no puede aprobar. */
    var $motivo = $('#aprob_motivo');
    if (!$motivo.length && $('#btnaprobar').length) {
        $motivo = $('<div id="aprob_motivo" class="tw-text-sm tw-text-gray-600 '
                  + 'dark:tw-text-gray-400 tw-italic"></div>').insertBefore($('#btnaprobar'));
    }
    if (d.puede_responder !== true && d.motivo_respuesta) {
        $motivo.text(d.motivo_respuesta).show();
    } else {
        $motivo.hide();
    }

    /* Con la orden en el circuito no se puede seguir editando: lo que aprobo
       el nivel 1 tiene que ser lo que ve el nivel 2. El procedimiento tambien
       lo rechaza, esto es para que no se pierda tiempo cargando. */
    var bloqueada = (d.estado_aprobacion === 'EN_APROBACION' || d.estado_aprobacion === 'APROBADA');

    $('#comp_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', bloqueada);
    $('#btnguardar').toggle(!bloqueada);
    $('#btneliminar').toggle(!bloqueada && $.trim(String($('#codigo_compras').val() || '')) !== '');
}

/* La pestana Aprobaciones solo cuando la compra existe. */
function actualizarPestanaAprobacionesCompra() {
    var hay  = $.trim(String($('#codigo_compras').val() || '')) !== '';
    var $tab = $('#nav_compras [data-panel="bloque_aprobaciones"]');
    $tab.toggle(hay);

    if (!hay && $tab.hasClass('activa')) {
        $('#nav_compras .tab-compras').first().trigger('click');
    }
}
$(document).on('shown.bs.modal', '#modalcomp', actualizarPestanaAprobacionesCompra);
$(document).ajaxComplete(actualizarPestanaAprobacionesCompra);

/* Vuelve a leer la compra despues de responder: el estado, el historial y los
   botones salen todos de la misma respuesta, asi no hay dos verdades. */
var _numeroOcAbierta = null;

function recargarCircuitoCompra() {
    /* cargarCompraEnModal() abre por NUMERO DE OC, no por el codigo interno
       -es lo que manda el enlace de la grilla-. El formulario no tiene ningun
       campo con el numero, asi que se guarda al cargar la compra. */
    if (_numeroOcAbierta && typeof cargarCompraEnModal === 'function') {
        cargarCompraEnModal(_numeroOcAbierta);
        return;
    }
    recargarListadoCompras();
}

$(document).on('click', '#btnenviar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_compras').val() || ''));
    if (codigo === '') { return; }

    swalEnModalCompra({
        title: 'Enviar a aprobación',
        text: 'Una vez enviada no vas a poder editarla hasta que te respondan. ¿Seguimos?',
        icon: 'question',
        showCancelButton: true,
        confirmButtonText: 'Sí, enviar',
        cancelButtonText: 'No'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({
            url: '../../controladores/compras.php?op=enviar_aprobacion',
            type: 'post',
            data: { codigo_compras: codigo, csrf: $('#comp_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Compras',
                    text: (data && data.error) ? data.error : 'No se pudo enviar.', icon: 'error' });
                return;
            }
            recargarCircuitoCompra();
            recargarListadoCompras();
            Swal.fire({ title: 'Enviada', text: 'La orden está esperando aprobación.', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo enviar la orden.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            Swal.fire({ title: 'Compras', text: msg, icon: 'error' });
        });
    });
});

function responderAprobacionCompra(resultado, comentario) {

    var codigo = $.trim(String($('#codigo_compras').val() || ''));
    if (codigo === '') { return; }

    $.ajax({
        url: '../../controladores/compras.php?op=responder_aprobacion',
        type: 'post',
        data: {
            codigo_compras: codigo,
            resultado: resultado,
            comentario: comentario || '',
            csrf: $('#comp_form input[name=csrf]').val()
        },
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Compras',
                text: (data && data.error) ? data.error : 'No se pudo registrar la respuesta.',
                icon: 'error' });
            return;
        }

        /* Se cierra el modal: quien aprueba o rechaza ya termino con esta
           orden, y dejarla abierta solo invita a volver a apretar. El cierre
           dispara 'hidden.bs.modal', que ya recarga el listado; se pide
           igual por si el modal no estaba visible. */
        $('#modalcomp').modal('hide');
        recargarListadoCompras();

        var dice = data.estado_aprobacion === 'APROBADA'  ? 'La orden quedó aprobada.'
                 : data.estado_aprobacion === 'RECHAZADA' ? 'La orden volvió a quien la creó.'
                 : 'Pasó al nivel ' + data.nivel_actual + '.';

        Swal.fire({ title: 'Listo', text: dice, icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo registrar la respuesta.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        Swal.fire({ title: 'Compras', text: msg, icon: 'error' });
    });
}

$(document).on('click', '#btnaprobar', function (e) {
    e.preventDefault();

    swalEnModalCompra({
        title: 'Aprobar',
        input: 'text',
        inputLabel: 'Comentario (opcional)',
        icon: 'question',
        showCancelButton: true,
        confirmButtonText: 'Aprobar',
        cancelButtonText: 'Cancelar'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }
        responderAprobacionCompra('APROBADA', r.value);
    });
});

$(document).on('click', '#btnrechazar', function (e) {
    e.preventDefault();

    /* El motivo es obligatorio: sin el, quien recibe el rechazo no sabe que
       corregir. Se valida aca, en el controlador y en el procedimiento. */
    swalEnModalCompra({
        title: 'Rechazar',
        input: 'text',
        inputLabel: 'Motivo del rechazo',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Rechazar',
        cancelButtonText: 'Cancelar',
        inputValidator: function (valor) {
            if (!valor || !valor.trim()) { return 'Escribí el motivo del rechazo.'; }
        }
    }).then(function (r) {
        if (!r.isConfirmed) { return; }
        responderAprobacionCompra('RECHAZADA', r.value);
    });
});

/* En un alta no hay circuito: se limpia lo que haya quedado de la compra
   anterior, si no el historial de esa se ve sobre el formulario en blanco. */
$(document).on('click', '#btnnuevo', function () {
    _numeroOcAbierta = null;
    pintarAprobacionesCompra(null);
    setTimeout(actualizarPestanaAprobacionesCompra, 0);
    marcarPreciosConIva(false);
});


/* =========================================================================
   PRECIOS CON IVA INCLUIDO

   El checkbox es lo que se ve; el que viaja es el hidden. Un checkbox sin
   marcar NO se manda en el POST, asi que sin el hidden el servidor no
   podria distinguir "lo destildaron" de "no llego el campo", y al
   destildarlo la compra se quedaria con el valor anterior.

   Una sola funcion escribe los dos, para que no puedan quedar diciendo
   cosas distintas.
   ========================================================================= */
function marcarPreciosConIva(valor) {
    $('#precios_con_iva_chk').prop('checked', !!valor);
    $('#precios_con_iva').val(valor ? '1' : '0');
}

$(document).on('change', '#precios_con_iva_chk', function () {
    $('#precios_con_iva').val(this.checked ? '1' : '0');
});



/* =========================================================================
   ABRIR UNA ORDEN DESDE LA NOTIFICACION

   El enlace de la campana trae ?compra=<codigo interno>. Se abre el modal y
   se carga esa orden, igual que si se hubiera hecho click en la grilla. Es lo
   mismo que ya hace Solicitud de Compra con ?solicitud=.

   Se saca el parametro de la barra de direcciones ANTES de abrir, con
   replaceState: si algo falla, un F5 no deja al usuario atrapado en un modal
   que no carga.
   ========================================================================= */
$(document).ready(function () {

    var params = new URLSearchParams(window.location.search);
    var codigo = params.get('compra');

    if (!codigo || !/^\d+$/.test(codigo)) { return; }

    try {
        params.delete('compra');
        var limpia = window.location.pathname + (params.toString() ? '?' + params.toString() : '');
        window.history.replaceState({}, '', limpia);
    } catch (e) {
        console.error('[Compras] no se pudo limpiar la URL:', e);
    }

    $('#lbltitulo').html('Editar Registro');

    abrirModalCompra(function () {
        cargarCompraEnModal({ codigo: codigo });
    });
});



/* =========================================================================
   GENERAR LA RECEPCION DE MERCADERIAS

   No crea nada aca: lleva a la pantalla de Recepcion con esta OC ya elegida,
   y alla se abre el alta con los renglones pendientes cargados. Lo unico que
   hay que escribir es cuanto llego y, si el producto lo pide, lote y
   vencimiento.
   ========================================================================= */
$(document).on('click', '#btngenerarRM', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_compras').val() || ''));
    if (codigo === '') { return; }

    window.location.href = '../Recepcion_Mercaderias/index.php?desde_compra=' + encodeURIComponent(codigo);
});
