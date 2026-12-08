/* =========================================================================
   LA BARRA "OPCIONES" DE LA GRILLA

   Estaba escrita DOS VECES en este archivo -una para el init normal y otra
   para el re-init del filtro- y las dos con el mismo defecto: el submenu
   "Exportar a" usaba <li class="dropdown-submenu">, y Bootstrap 5 NO TRAE
   menus anidados. Ninguna hoja de estilos define esa clase, asi que el <ul>
   de adentro nunca recibia .show ni quedaba posicionado: el "Exportar a" se
   veia, se apretaba, y no pasaba nada.

   Ahora la barra se arma en UN solo lugar, con el mismo patron que ya
   funciona en Usuarios, Roles y en vistas/Clases/Listar.js. Ver
   claude/barra-de-la-grilla-y-cache.md.
   ========================================================================= */
function barraDeOpcionesProductos(intento) {

    /* ESPERAR A QUE EXISTA EL CONTENEDOR.

       Al filtrar, DataTables destruye y vuelve a crear .dt-buttons, y
       initComplete corre ANTES de que el contenedor nuevo este puesto. El
       append caia sobre un conjunto vacio -jQuery no se queja- y el menu
       simplemente no aparecia. Se reintenta unas pocas veces y se abandona:
       si despues de un segundo no esta, no va a estar. */
    intento = intento || 0;
    if ($('.dt-buttons').length === 0) {
        if (intento < 10) { setTimeout(function () { barraDeOpcionesProductos(intento + 1); }, 100); }
        return;
    }

    /* Si el menu ya esta puesto no se toca NADA: es lo que corta la
       realimentacion del observador de mas abajo. */
    if (document.getElementById('btnOpciones')) { return; }

    /* El filtro rearma la tabla entera, y DataTables tira y recrea
       .dt-buttons. Se saca el menu anterior antes de poner el nuevo: asi
       llamar de mas no duplica nada. */
    $('.dt-buttons .dropdown').remove();

    $('.dt-buttons').append(
        '<div class="dropdown d-inline-block ms-2">' +
        '  <button class="dt-button btn btn-light btn-sm dropdown-toggle" type="button"' +
        '          id="btnOpciones" data-bs-toggle="dropdown" aria-expanded="false"' +
        '          data-bs-auto-close="outside"' +
        '          style="font-size:14px; padding:6px 12px; height:40px;">Opciones</button>' +
        '  <ul class="dropdown-menu">' +
        '    <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>' +
        '    <li><hr class="dropdown-divider"></li>' +
        '    <li class="submenu-exportar">' +
        '      <a class="dropdown-item dropdown-toggle" href="#" id="abrirExportar"' +
        '         aria-expanded="false">Exportar a</a>' +
        '      <ul class="dropdown-menu">' +
        '        <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>' +
        '        <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>' +
        '      </ul>' +
        '    </li>' +
        '  </ul>' +
        '</div>');

    if (!document.getElementById('estilo-submenu-exportar')) {
        $('head').append(
            '<style id="estilo-submenu-exportar">' +
            '.submenu-exportar { position: relative; }' +
            '.submenu-exportar > .dropdown-menu { top: 0; left: 100%; margin-top: -.5rem; }' +
            '@media (max-width: 575.98px) {' +
            '  .submenu-exportar > .dropdown-menu { position: static; left: auto;' +
            '    margin-top: 0; border: 0; padding-left: 1rem; }' +
            '}' +
            '</style>');
    }

    /* El handler va atado DIRECTO al elemento, no delegado en document:
       delegado corre cuando el evento YA llego a document, que es donde
       escucha Bootstrap, y el stopPropagation llega tarde. El sintoma es un
       submenu con .show pero de tamano cero, porque su padre ya se cerro. */
    $('#abrirExportar').on('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        var sub = $(this).next('.dropdown-menu');
        sub.toggleClass('show');
        $(this).attr('aria-expanded', sub.hasClass('show') ? 'true' : 'false');
    });

    function cerrarOpciones() {
        $('.submenu-exportar > .dropdown-menu').removeClass('show');
        $('#abrirExportar').attr('aria-expanded', 'false');
        var boton = document.getElementById('btnOpciones');
        if (boton && window.bootstrap && bootstrap.Dropdown) {
            bootstrap.Dropdown.getOrCreateInstance(boton).hide();
        }
    }

    $('#exportExcel').on('click', function (e) {
        e.preventDefault();
        cerrarOpciones();
        $('#btnExcelHidden').click();
    });
    $('#exportCsv').on('click', function (e) {
        e.preventDefault();
        cerrarOpciones();
        $('#btnCsvHidden').click();
    });
}

/* Estos dos cuelgan de document, que no se rearma nunca: van UNA sola vez.
   Sin la guarda se acumularia uno por cada vez que se rehace la tabla, o sea
   uno por cada filtrada.

   El enganche a init.dt es el que cubre los re-inits que no pasan por este
   archivo. No alcanza solo: con serverSide ese evento espera a que termine la
   primera carga, y si ese ajax falla -sesion vencida- no llega nunca, justo
   cuando mas falta hace el menu. Por eso ademas se llama directo. */
if (!window.__barraProductosEnganchada) {
    window.__barraProductosEnganchada = true;
    $(document).on('hidden.bs.dropdown', function () {
        $('.submenu-exportar > .dropdown-menu').removeClass('show');
        $('#abrirExportar').attr('aria-expanded', 'false');
    });
    /* La barra se arma desde los dos lugares que la necesitan: aca, en el
       init normal, y en el initComplete de filtro_productos.js, que es el
       que corre cuando el filtro rearma la tabla entera.

       NOTA SOBRE UN DIAGNOSTICO EQUIVOCADO, por si alguien lo repite: al
       probar esto por primera vez la pantalla parecia colgarse, y lo anote
       como que enganchar el evento init.dt realimentaba el ciclo de
       dibujado de fixedHeader. ERA FALSO. Lo que colgaba la pantalla eran
       cuatro alert() de depuracion que habian quedado vivos en la funcion
       de "Borrar Filtro": un alert detiene el navegador hasta que alguien
       aprieta Aceptar. Se comprobo volviendo a poner los archivos
       originales -sin una linea mia- y la pantalla se colgaba igual. */
}

//
//
//
//$(document).on("click","#btnnuevo",function(){
//    /* TODO: Limpiar informacion */
//    $('#codigoproducto').val('0');
//    $('#nombre').val('');
//    $('#descripcion_corta').val('');
//    $('#descripcion_larga').val('');
//    $('#codesta').val('');
//    $('#sku').val('');
//    $('#codigo_barras').val('');
//    $('#codigo_externo').val('');
//    $('#codigo_marca').val('');
//    $('#codtip').val('');
//    $('#codigo_unidad').val('');
//    $('#contenido_neto').val('');
//    $('#unidad_contenido').val('');
//    $('#color').val('');
//    $('#talla').val('');
//    $('#modelo').val('');
//    $('#temporada').val('');
//    $('#codigo_impuesto').val('');
//    $('#costo_estandar').val('');
//    $('#costo_promedio').val('');
//    $('#margen_objetivo').val('');
//    $('#stock_minimo').val('');
//    $('#stock_maximo').val('');
//    $('#punto_reorden').val('');
//    $('#metodo_valuacion').val('');
//    $('#lead_time_dias').val('');
//    $('#peso_neto_kg').val('');
//    $('#peso_bruto_kg').val('');
//    $('#largo_cm').val('');
//    $('#ancho_cm').val('');
//    $('#alto_cm').val('');
//    $('#unidades_por_caja').val('');
//    $('#cajas_por_pallet').val('');
//    $('#pais_origen').val('');
//    $('#nivel').val('');
//    $('#codigo').val('');
//    // Limpiar checkboxes
//    $('#gestiona_stock').prop('checked', false);
//    $('#requiere_lote').prop('checked', false);
//    $('#requiere_serie').prop('checked', false);
//    $('#requiere_caducidad').prop('checked', false);
//    // Desmarcar árbol
//    if ($('#miArbol').length) {
//        try {
//            $('#miArbol').jstree('uncheck_all');
//        } catch(e) {}
//    }
//    $('#modalprod').modal('show');
//});

/* =========================================================================
   NUEVO  -  Y ESTO ERA UNA PERDIDA DE DATOS, NO UNA MOLESTIA

   El handler decia /* TODO: Limpiar informacion *\/ y solo abria el modal.

   Es el MISMO formulario que usa editar(). Medido el 2026-11-01: abriendo el
   producto 1060 y apretando Nuevo despues, el formulario quedaba con 29
   campos todavia cargados, el titulo seguia diciendo "Editar Producto" y
   -lo peor- #codigo_producto seguia valiendo 1060. Apretar Guardar ahi
   SOBREESCRIBIA el producto 1060 en vez de crear uno nuevo, y sin avisar
   nada.

   Esto ya estaba arreglado una vez: esta anotado en
   claude/arreglos-2026-10-17.md. El arreglo se perdio en algun momento, muy
   probablemente al pisar el archivo entero con una copia. Por eso vuelve
   escrito aca, y no en otro lado.

   Se limpia lo mismo que llena editar(): campos, combos, casillas, el arbol
   de familias y el codigo. Y se repone el titulo, que es lo que le dice al
   usuario en que esta.
   ========================================================================= */
$(document).on("click","#btnnuevo",function(){

    var f = document.getElementById('prod_form');
    if (f) { f.reset(); }

    /* reset() devuelve cada campo a su valor del HTML, que NO es
       necesariamente vacio: un value escrito en el markup vuelve. Y a los
       hidden como #codigo_producto no los limpia si traen value. Asi que lo
       que importa se limpia a mano. */
    $('#prod_form').find('input[type=text], input[type=number], input[type=hidden], textarea')
        .not('[name=csrf]').val('');
    $('#prod_form').find('select').val('');
    $('#prod_form').find('input[type=checkbox], input[type=radio]').prop('checked', false);
    $('#codigo_producto').val('');

    /* El arbol de familias no es un input: no lo toca ni reset() ni el .val()
       de arriba, y editar() le deja marcado el nodo del producto anterior. */
    try {
        var tree = $('#miArbol').jstree(true);
        if (tree) { tree.uncheck_all(); tree.deselect_all(); }
    } catch (e) {}

    $('#lbltitulo').text('Nuevo Producto');

    /* En un alta no hay nada que dar de baja: el boton del pie se esconde.
       Hace falta esconderlo explicitamente porque editar() lo muestra, y el
       modal es el MISMO para alta y edicion: sin esto, entrar a editar un
       producto y despues apretar Nuevo dejaba el boton de baja a la vista. */
    $('#btnbaja').addClass('d-none').removeData('codigo');

    $('#modalprod').modal('show');
});


/* =========================================================================
   LA GRILLA NORMAL, AHORA EN UNA FUNCION CON NOMBRE

   Este init estaba suelto adentro de $(document).ready, asi que solo se
   podia ejecutar al cargar la pantalla. "Borrar Filtro" no tenia como
   volver a armar ESTA grilla, y entonces armaba otra por su cuenta
   pegandole a compartidos/funciones2.php?op=borrar_productos.

   Las dos NO daban lo mismo. Medido el 2026-11-01 en Productos:

       controladores/productos.php?op=listar  ->  27 filas,  50 columnas
       funciones2.php?op=borrar_productos     ->  29 filas,  51 columnas

   Las dos filas de mas eran los productos 1059 (Inactivo) y 1063
   (Pendiente), que el listado normal no muestra. O sea que apretar "Borrar
   Filtro" no limpiaba el filtro: cambiaba la pantalla por otra parecida,
   con dos productos que antes no estaban y una columna corrida. Y el
   buscador desaparecia, porque ese otro init decia searching: false.

   Con la funcion con nombre, borrar el filtro es volver a llamar a lo mismo
   que se llamo al entrar. Es la unica forma de que "deja la tabla como
   estaba" sea cierto y no una casualidad.

   El cableado del scroll y las flechas NO entra aca: engancha un listener
   en document y volver a correrlo en cada filtro los iria apilando.
   ========================================================================= */
if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

window.grillaNormalProductos = function () {

    $.fn.dataTable.ext.errMode = 'none';

    var tabla = $('#tabla_datos').DataTable({
        processing: true,
        /* NO ES SERVER-SIDE, Y DECIRLO ERA EL PROBLEMA.

           La grilla se declaraba serverSide: true, pero el controlador
           -controladores/productos.php, op=listar- IGNORA start, length y
           search: siempre devuelve TODAS las filas, y manda como total la
           cantidad que acaba de mandar. O sea que de servidor no hace nada.

           Por eso estaban apagados el paginado, el buscador y el contador:
           con serverSide: true y el paginado encendido, DataTables pide la
           pagina 2 y recibe la lista entera otra vez, y el contador miente.
           Apagarlos tapaba el sintoma: quedaba una grilla sin paginar, sin
           buscar y sin decir cuantos registros hay. Con 27 productos se
           vive; con dos mil es una pared, porque tampoco hay como buscar uno.

           Lo honesto es dejar de decir que es server-side: los datos ya
           llegan completos, asi que DataTables puede paginar, buscar y
           contar del lado del navegador, que es lo que de verdad esta
           pasando. No cambia cuantos datos viajan -ya viajaban todos- y el
           usuario recupera las tres cosas.

           El dia que la tabla crezca de verdad, el arreglo es al reves:
           que op=listar respete start, length y search y devuelva el total
           posta, y recien ahi volver a poner serverSide: true. */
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
        lengthMenu: [[10, 25, 50, 100, -1], [10, 25, 50, 100, "Todos"]],
        scrollX: true,
        fixedHeader: true,
        scrollY: "400px",
        scrollCollapse: true,
        responsive: false,
        autoWidth: false,
        order: [[0, "desc"]],
        columnDefs: window.COLUMNDEFS_PRODUCTOS,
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
        ajax: {
            url: "../../controladores/productos.php?op=listar",
            type: "post"
        },
        destroy: true,
        language: {
            sProcessing: "Procesando...",
            sZeroRecords: "No se encontraron resultados",
            sEmptyTable: "Ningún dato disponible en esta tabla",
            sLoadingRecords: "Cargando...",
            sSearch: "Buscar:",
            sLengthMenu: "Mostrar _MENU_ por página",
            sInfo: "Mostrando _START_ a _END_ de _TOTAL_",
            sInfoEmpty: "Sin registros",
            sInfoFiltered: "(filtrados de _MAX_ en total)",
            oPaginate: { sFirst: "Primero", sLast: "Último", sNext: "Siguiente", sPrevious: "Anterior" }
        },
        drawCallback: function(settings) {
            var total = this.api().rows().count();
            $('#totalRegistros').text("Total de registros: " + total);
        }
    });

    barraDeOpcionesProductos();
    return tabla;
};

$(document).ready(function(){

    window.grillaNormalProductos();

    /* ======= SCROLL FIJO ======= */
    $('#scrollBarInner').width($('#tabla_datos').width());

    const tableContainer = $('#tabla_datos').parent()[0];
    document.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowRight') tableContainer.scrollLeft += 50;
        if (e.key === 'ArrowLeft')  tableContainer.scrollLeft -= 50;
        if (e.key === 'ArrowDown')  tableContainer.scrollTop += 50;
        if (e.key === 'ArrowUp')    tableContainer.scrollTop -= 50;
    });
});  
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
//                text: 'Opciones',
//                className: 'btn btn-light btn-sm',
//                action: function () {
//                    var offcanvas = new bootstrap.Offcanvas(document.getElementById('offcanvasOpciones'));
//                    offcanvas.show();
//                }
//            },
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
//        ajax: {
//            url: "../../controladores/productos.php?op=listar",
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
//    // Eventos del offcanvas
//    $('#exportExcel').on('click', function(e){
//        e.preventDefault();
//        $('#btnExcelHidden').click();
//        bootstrap.Offcanvas.getInstance(document.getElementById('offcanvasOpciones')).hide();
//    });
//
//    $('#exportCsv').on('click', function(e){
//        e.preventDefault();
//        $('#btnCsvHidden').click();
//        bootstrap.Offcanvas.getInstance(document.getElementById('offcanvasOpciones')).hide();
//    });
//
//    /* ======= SCROLL FIJO + FLECHAS ======= */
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


    
/* =========================================================================
   DAR DE BAJA

   La version anterior MENTIA. Mandaba el POST y, sin esperar la respuesta,
   recargaba la grilla y mostraba "Registro Eliminado": si la baja fallaba,
   la pantalla decia que habia salido igual. Y no podia ser de otra manera,
   porque controladores/productos.php?op=eliminar no contestaba NADA: ni
   JSON, ni un codigo de estado. Ahora contesta, y esto espera la respuesta.

   Es el mismo falso "guardado correctamente" que se arreglo en Compras.

   El codigo de usuario ya NO viaja en el POST: lo toma el controlador de la
   sesion. Si viniera del formulario, cualquiera podria firmar la baja con el
   codigo de otro.

   Se llama BAJA y no "eliminar" porque eso es lo que hace: EliminarProducto
   es baja logica. Decirle eliminar hace creer que el producto desaparece, y
   despues nadie entiende por que sigue apareciendo al mostrar los anulados.
   ========================================================================= */

/* SweetAlert colgado del MODAL, no del body.

   La confirmacion se abre con el modal abierto, y Bootstrap le atrapa el
   foco a todo lo que quede afuera: un SweetAlert colgado del body se ve,
   pero no se le puede dar ni a Confirmar ni a Cancelar con el teclado. Es el
   mismo truco que swalEnModalCli() en Clientes. */
function swalEnModalProd(opciones) {
    var modal = document.getElementById('modalprod');
    var conf = $.extend({}, opciones);
    if (modal && $('#modalprod').hasClass('show')) {
        conf.target = modal;
        conf.heightAuto = false;
    }
    return Swal.fire(conf);
}

function darDeBaja(codigo_producto) {

    var cod = String(codigo_producto === null || codigo_producto === undefined
                     ? '' : codigo_producto).trim();
    if (!/^\d+$/.test(cod)) {
        swalEnModalProd({ title: 'No se puede dar de baja',
                          text: 'No tengo el codigo del producto.', icon: 'error' });
        return;
    }

    swalEnModalProd({
        title: 'Dar de baja',
        /* NO PROMETER LO QUE LA PANTALLA NO TIENE.

           El primer texto que escribi decia "se puede volver a ver con los
           anulados". Es falso en esta pantalla: Productos NO tiene filtro de
           anulados ni boton de Reactivar -lo busque en el controlador y en el
           modelo y no existe ninguno-. La baja es logica, asi que el dato
           queda en la base, pero desde aca no hay vuelta atras. Eso es lo que
           tiene que decir el cartel. */
        text: 'El producto deja de aparecer en el listado y desde esta pantalla no hay forma de volver a activarlo. Confirmas?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Dar de baja',
        cancelButtonText: 'Cancelar',
        reverseButtons: true
    }).then(function (result) {

        if (!result.value) { return; }

        $('#btnbaja').prop('disabled', true);

        $.ajax({
            url: '../../controladores/productos.php?op=eliminar',
            type: 'post',
            dataType: 'json',
            data: { codigo_producto: cod }
        })
        .done(function (r) {
            if (r && r.success) {
                $('#modalprod').modal('hide');
                $('#tabla_datos').DataTable().ajax.reload(null, false);
                Swal.fire({ title: 'Productos',
                            text: 'El producto quedo dado de baja.', icon: 'success' });
            } else {
                swalEnModalProd({ title: 'No se pudo dar de baja',
                    text: (r && r.error) ? r.error : 'El servidor no confirmo la baja.',
                    icon: 'error' });
            }
        })
        .fail(function (xhr) {
            /* El 401 lo atiende el manejador global de html/sesion_vencida.js:
               es uno para toda la pantalla y no hace falta repetirlo aca. */
            if (xhr && xhr.status === 401) { return; }

            var msg = 'No se pudo dar de baja el producto.';
            try {
                var j = JSON.parse(xhr.responseText);
                if (j && j.error) { msg = j.error; }
            } catch (e) {}
            swalEnModalProd({ title: 'No se pudo dar de baja', text: msg, icon: 'error' });
        })
        .always(function () {
            $('#btnbaja').prop('disabled', false);
        });
    });
}

$(document).off('click.bajaprod').on('click.bajaprod', '#btnbaja', function () {
    darDeBaja($(this).data('codigo') || $('#codigo_producto').val());
});


function imprimirProcedure(nombreSP, params) {
    let sql = `EXEC ${nombreSP} `;
    let valores = [];

    for (const key in params) {
        let valor = params[key];
        if (typeof valor === 'string') {
            valor = `'${valor}'`; // comillas para strings
        }
        valores.push(`@${key} = ${valor}`);
    }

    sql += valores.join(", ");
    console.log(sql); // lo ves en consola
    return sql;
}

//function guardar(e){
//    e.preventDefault();
//    var formData = new FormData($("#prod_form")[0]);
//    /* TODO: Guardar Informacion */
//    
//        let params = {};
//    formData.forEach((value, key) => {
//        params[key] = value;
//    });
//
////     Imprimir el SP con los datos
//    imprimirProcedure("sp_guardar_producto", params);
//
//
//    
//    $.ajax({
//        url:"../../controladores/productos.php?op=guardar",
//        type:"POST",
//        data:formData,
//        contentType:false,
//        processData:false,
//        success:function(data){
//            // Intentar interpretar respuesta (si no se puede, NO mostrar error: ya se guardó)
//            var resp = null;
//            try {
//                resp = (typeof data === "string") ? JSON.parse(data) : data;
//            } catch (err) {
//                resp = null;
//            }
//
//            // Si el backend devuelve status=error, mostramos error. Si no, éxito.
//            if (resp && resp.status && resp.status !== "ok") {
//                const msg = resp.message || "No se pudo guardar el registro";
//                if (typeof Swal !== "undefined") {
//                    Swal.fire({ title: "Error", text: msg, icon: "error" });
//                } else if (typeof swal !== "undefined") {
//                    swal.fire({ title: "Error", text: msg, icon: "error" });
//                } else {
//                    alert(msg);
//                }
//                return;
//            }
//
//            // Cerrar modal (Bootstrap 5) - primero, para que aunque falle la tabla igual se cierre
//            try {
//                var modalEl = document.getElementById("modalprod");
//                if (modalEl && typeof bootstrap !== "undefined" && bootstrap.Modal) {
//                    var instance = bootstrap.Modal.getInstance(modalEl);
//                    if (!instance) instance = new bootstrap.Modal(modalEl);
//                    instance.hide();
//                } else if (typeof $('#modalprod').modal === "function") {
//                    // fallback si existe plugin jQuery modal (Bootstrap 4)
//                    $('#modalprod').modal('hide');
//                } else if (modalEl) {
//                    // último recurso: ocultar manualmente
//                    modalEl.classList.remove('show');
//                    modalEl.setAttribute('aria-hidden', 'true');
//                    modalEl.style.display = 'none';
//                    document.body.classList.remove('modal-open');
//                    document.body.style.removeProperty('padding-right');
//                    // remover backdrop
//                    document.querySelectorAll('.modal-backdrop').forEach(function(b){ b.remove(); });
//                }
//            } catch (e) {
//                // no-op
//            }
//
//            /* TODO: Mensaje de sweetalert */
//            var okMsg = (resp && resp.message) ? resp.message : "Registro Confirmado";
//            if (typeof Swal !== "undefined") {
//                Swal.fire({ title:'Productos', text: okMsg, icon: 'success' });
//            } else if (typeof swal !== "undefined") {
//                swal.fire({ title:'Productos', text: okMsg, icon: 'success' });
//            } else {
//                alert(okMsg);
//            }
//
//            // Recargar tabla (al final, y protegido)
//            try {
//                if ($.fn.DataTable && $.fn.DataTable.isDataTable && $.fn.DataTable.isDataTable('#tabla_datos')) {
//                    $('#tabla_datos').DataTable().ajax.reload(null, false);
//                }
//            } catch (e) {
//                console.warn("No se pudo recargar DataTable:", e);
//            }
//        },
//        error: function(xhr, status, error) {
//            console.error("Error AJAX:", status, error, xhr && xhr.responseText);
//            const msg = "No se pudo guardar el registro";
//            if (typeof Swal !== "undefined") {
//                Swal.fire({ title: "Error", text: msg, icon: "error" });
//            } else if (typeof swal !== "undefined") {
//                swal.fire({ title: "Error", text: msg, icon: "error" });
//            } else {
//                alert(msg);
//            }
//        }
//    });
//}


function guardar(e) {
    e.preventDefault();

    var formData = new FormData($("#prod_form")[0]);

    // Debug opcional
    let params = {};
    formData.forEach((value, key) => {
        params[key] = value;
    });
    imprimirProcedure("sp_guardar_producto", params);

    $.ajax({
        url: "../../controladores/productos.php?op=guardar",
        type: "POST",
        data: formData,
        contentType: false,
        processData: false,

        success: function (data) {
            var resp = null;

            try {
                resp = (typeof data === "string") ? JSON.parse(data) : data;
            } catch (err) {
                resp = null;
            }

            // ❌ Error del backend
            if (resp && resp.status && resp.status !== "ok") {
                const msg = resp.message || "No se pudo guardar el registro";

                if (typeof Swal !== "undefined") {
                    Swal.fire({ title: "Error", text: msg, icon: "error" });
                } else {
                    alert(msg);
                }
                return;
            }

            // ✅ Cerrar modal
            try {
                var modalEl = document.getElementById("modalprod");

                if (modalEl && typeof bootstrap !== "undefined" && bootstrap.Modal) {
                    var instance = bootstrap.Modal.getInstance(modalEl);
                    if (!instance) instance = new bootstrap.Modal(modalEl);
                    instance.hide();
                } else if (typeof $('#modalprod').modal === "function") {
                    $('#modalprod').modal('hide');
                } else if (modalEl) {
                    modalEl.classList.remove('show');
                    modalEl.setAttribute('aria-hidden', 'true');
                    modalEl.style.display = 'none';
                    document.body.classList.remove('modal-open');
                    document.body.style.removeProperty('padding-right');
                    document.querySelectorAll('.modal-backdrop').forEach(function (b) { b.remove(); });
                }
            } catch (e) {}

            // ✅ Mensaje de éxito
            var okMsg = (resp && resp.message) ? resp.message : "Registro Confirmado";

            if (typeof Swal !== "undefined") {
                Swal.fire({
                    title: 'Productos',
                    text: okMsg,
                    icon: 'success'
                });
            } else {
                alert(okMsg);
            }

            // 🔥 RECARGAR DATATABLE (CORRECTO)
            try {
                if (tabla && $.fn.DataTable.isDataTable('#tabla_datos')) {
                    tabla.ajax.reload(null, false); // 🔥 mantiene posición
                }
            } catch (e) {
                console.warn("Error recargando DataTable:", e);
            }
        },

        error: function (xhr, status, error) {
            console.error("Error AJAX:", status, error, xhr && xhr.responseText);

            const msg = "No se pudo guardar el registro";

            if (typeof Swal !== "undefined") {
                Swal.fire({ title: "Error", text: msg, icon: "error" });
            } else {
                alert(msg);
            }
        }
    });
    
    /* ANTES ACA ESTABA COPIADO, PALABRA POR PALABRA, EL MISMO INIT DE LA
       GRILLA QUE HAY MAS ARRIBA (unas 100 lineas), para redibujarla despues
       de guardar. Dos copias de la misma cosa se separan: cuando arriba se
       arreglo el serverSide y el paginado, esta copia se quedo vieja.

       Ademas volvia a enganchar el listener de teclado en document en cada
       guardado, asi que las flechas se iban multiplicando.

       Ahora llama a la misma funcion de arriba. */
    window.grillaNormalProductos();
}

function init(){
    // Importante: el submit es del FORM, no del DIV del modal
    $("#prod_form").on("submit",function(e){
        guardar(e);
    });
}
init();



function editar(codigo_producto){
    $.post("../../controladores/productos.php?op=mostrar",{codigo_producto:codigo_producto},function(data){
        data = JSON.parse(data);
//        console.log("Datos recibidos del backend:", data);

        // Campos básicos
        if ($('#codigo_producto').length) $('#codigo_producto').val(data.codigo_producto);
        if ($('#nombre').length) $('#nombre').val(data.nombre);
        if ($('#descripcion_corta').length) $('#descripcion_corta').val(data.descripcion_corta);
        if ($('#descripcion_larga').length) $('#descripcion_larga').val(data.descripcion_larga);
        if ($('#fecha_alta').length) $('#fecha_alta').val(data.fecha_alta);
        if ($('#fecha_baja').length) $('#fecha_baja').val(data.fecha_baja);
        if ($('#codesta').length) $('#codesta').val(data.codesta);
        if ($('#nomesta').length) $('#nomesta').val(data.nomesta);
        if ($('#codusu').length) $('#codusu').val(data.codusu);
        if ($('#nomusu').length) $('#nomusu').val(data.nomusu);
        if ($('#sku').length) $('#sku').val(data.sku);
        if ($('#codigo_barras').length) $('#codigo_barras').val(data.codigo_barras);
        if ($('#codigo_externo').length) $('#codigo_externo').val(data.codigo_externo);
        if ($('#codigo_marca').length) $('#codigo_marca').val(data.codigo_marca);
        if ($('#nombre_marca').length) $('#nombre_marca').val(data.nombre_marca);
        if ($('#codtip').length) $('#codtip').val(data.codtip);
        if ($('#nomtip').length) $('#nomtip').val(data.nomtip);
        if ($('#codigo_unidad').length) $('#codigo_unidad').val(data.codigo_unidad);
        if ($('#nombre_unidad').length) $('#nombre_unidad').val(data.nombre_unidad);
        if ($('#contenido_neto').length) $('#contenido_neto').val(data.contenido_neto);
        if ($('#unidad_contenido').length) $('#unidad_contenido').val(data.unidad_contenido);
        if ($('#color').length) $('#color').val(data.color);
        if ($('#talla').length) $('#talla').val(data.talla);
        if ($('#modelo').length) $('#modelo').val(data.modelo);
        if ($('#temporada').length) $('#temporada').val(data.temporada);
        if ($('#codigo_impuesto').length) $('#codigo_impuesto').val(data.codigo_impuesto);
        if ($('#nombre_impuesto').length) $('#nombre_impuesto').val(data.nombre_impuesto);
        if ($('#costo_estandar').length) $('#costo_estandar').val(data.costo_estandar);
        if ($('#costo_promedio').length) $('#costo_promedio').val(data.costo_promedio);
        if ($('#margen_objetivo').length) $('#margen_objetivo').val(data.margen_objetivo);
        if ($('#gestiona_stock').length) $('#gestiona_stock').prop('checked', data.gestiona_stock == 1 || data.gestiona_stock == '1');
        if ($('#stock_minimo').length) $('#stock_minimo').val(data.stock_minimo);
        if ($('#stock_maximo').length) $('#stock_maximo').val(data.stock_maximo);
        if ($('#punto_reorden').length) $('#punto_reorden').val(data.punto_reorden);
        if ($('#metodo_valuacion').length) $('#metodo_valuacion').val(data.metodo_valuacion);
        if ($('#requiere_lote').length) $('#requiere_lote').prop('checked', data.requiere_lote == 1 || data.requiere_lote == '1');
        if ($('#requiere_serie').length) $('#requiere_serie').prop('checked', data.requiere_serie == 1 || data.requiere_serie == '1');
        if ($('#requiere_caducidad').length) $('#requiere_caducidad').prop('checked', data.requiere_caducidad == 1 || data.requiere_caducidad == '1');
        if ($('#lead_time_dias').length) $('#lead_time_dias').val(data.lead_time_dias);
        if ($('#peso_neto_kg').length) $('#peso_neto_kg').val(data.peso_neto_kg);
        if ($('#peso_bruto_kg').length) $('#peso_bruto_kg').val(data.peso_bruto_kg);
        if ($('#largo_cm').length) $('#largo_cm').val(data.largo_cm);
        if ($('#ancho_cm').length) $('#ancho_cm').val(data.ancho_cm);
        if ($('#alto_cm').length) $('#alto_cm').val(data.alto_cm);
        if ($('#unidades_por_caja').length) $('#unidades_por_caja').val(data.unidades_por_caja);
        if ($('#cajas_por_pallet').length) $('#cajas_por_pallet').val(data.cajas_por_pallet);
        if ($('#pais_origen').length) $('#pais_origen').val(data.pais_origen);
        if ($('#nivel').length) $('#nivel').val(data.nivel);
        if ($('#codigo').length) $('#codigo').val(data.codigo);

        // Marcar el nodo en el árbol si existe
//if ($('#miArbol').length && $('#miArbol').jstree(true) && data.nivel && data.codigo) {
//    var tree = $('#miArbol').jstree(true);
//
//    // Limpia selección previa
//    tree.uncheck_all();
//
//    // Busca el nodo que coincida con nivel y código
//    tree.get_json('#', {flat: true}).forEach(function(node) {
//        if (node.id == data.nivel && node.data == data.codigo) {
//            // Marca el nodo
//            tree.check_node(node.id);
//
//            // Abre todos los padres para que quede visible
//            var parent = node.parent;
//            while (parent && parent !== "#") {
//                tree.open_node(parent);
//                parent = tree.get_node(parent).parent;
//            }
//
//            // También abre el propio nodo si tiene hijos
//            tree.open_node(node.id);
//        }
//        
//    });
//}


/* =========================================================================
   ACA HABIA UN ready.jstree CON tree.open_all().

   Era resto de la implementacion vieja del arbol -todo lo que lo rodea ya
   estaba comentado, esto quedo vivo por descuido- y hacia dos danios:

   1. open_all() desplegaba las 241 ramas cada vez que se abria el modal. Se
      notaba sobre todo al EDITAR un producto: el arbol aparecia entero
      abierto y habia que recorrerlo a mano para encontrar el nodo tildado.

   2. Adentro del setTimeout usaba una variable 'data' que en este punto no
      existe, asi que tiraba un ReferenceError. Como pasaba dentro de un
      temporizador, el error no cortaba nada visible y nadie lo veia.

   El armado del arbol vive ahora en vistas/productos/formulario_productos.php,
   junto al <div id="miArbol">: se arma plegado, al editar deja tildado el
   nodo del producto SIN abrir ramas, y la ruta se muestra en texto arriba
   del arbol.

   No lo repongas.
   ========================================================================= */



        // Actualizar título del modal
        $('#lbltitulo').text('Editar Producto');

        /* El boton de baja del pie solo tiene sentido editando: en un alta no
           hay nada que dar de baja. Arranca con d-none en el HTML. */
        $('#btnbaja').removeClass('d-none').data('codigo', codigo_producto);
    });

    // Mostrar Modal
    $('#modalprod').modal('show');
}

// Inicialización duplicada eliminada - el DataTable ya se inicializa arriba en $(document).ready

/* =========================================================================
   EL ENLACE VA SOBRE EL CODIGO  -  EL PATRON DEL RESTO DEL SISTEMA

   Productos tenia dos columnas de botones por fila: el lapiz de editar y el
   tacho de eliminar. Se fueron de las tres puntas que las armaban
   -controladores/productos.php, filas_de_productos() en
   compartidos/funciones2.php y los <th> de index.php- y la pantalla quedo
   como Clientes, Mascotas, Empleados, Usuarios y Roles:

     - el producto se abre haciendo clic en su CODIGO, pintado como enlace;
     - dar de baja esta en el pie del modal, separado de Guardar.

   Por que sobre el codigo y no sobre el nombre: es el dato que identifica al
   producto y el que no se repite. Es lo mismo que se hizo en Empleados y
   Usuarios (targets: 0).

   EL render DEVUELVE EL DATO CRUDO CUANDO NO ES 'display'. Sin eso, la
   exportacion a Excel y a CSV se lleva la etiqueta <a> adentro de la celda:
   el archivo sale con HTML en vez del codigo.

   EL CLIC VA DELEGADO sobre #tabla_datos, no sobre cada enlace: DataTables
   vuelve a armar las filas en cada recarga, en cada cambio de pagina y en
   cada filtro, y un handler puesto sobre los enlaces se pierde en la primera
   recarga. Con .off() antes, para que no se apile uno por rearmado.

   La variable es global a proposito: filtro_productos.js la reusa, porque el
   filtro rearma la tabla entera y sin repetir el columnDefs las filas dejan
   de abrirse despues de filtrar.
   ========================================================================= */
window.COLUMNDEFS_PRODUCTOS = [
    {
        targets: 0,
        render: function (data, type) {
            if (type !== 'display') { return data; }
            var cod = String(data === null || data === undefined ? '' : data).trim();
            if (!/^\d+$/.test(cod)) { return data; }
            return '<a href="#" class="abrir-producto" data-codigo="' + cod + '">' + cod + '</a>';
        }
    }
];

$('#tabla_datos').off('click.abrirprod').on('click.abrirprod', 'a.abrir-producto',
    function (e) {
        e.preventDefault();
        var cod = $(this).data('codigo');
        if (cod && typeof editar === 'function') { editar(cod); }
    });
