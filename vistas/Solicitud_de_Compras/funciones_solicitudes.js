/* =========================================================================
   SOLICITUD DE COMPRA - JS del modulo

   Copia de vistas/Compras/funciones_compras.js. Misma arquitectura y mismos
   controles; lo que cambia es del negocio:

     - el detalle no tiene precio ni total: tiene CANTIDAD y UNIDAD DE MEDIDA;
     - la solicitud se abre por NUMERO SC, no por el codigo interno;
     - no hay proveedor ni moneda, asi que hay dos combos a refrescar y no
       cinco.

   Se dejo afuera el codigo comentado que arrastraba el original.

   CONTROL DE DEPENDENCIAS. Este archivo necesita, EN ESTE ORDEN:
     1. jQuery, Bootstrap, DataTables y SweetAlert2   (vistas/html/js.php)
     2. Listar.js y Filtro.js                          (vistas/Clases/)
     3. El HTML del modal                              (formulario_solicitudes.php)
     4. recien despues, este archivo
   Si falta algo, esto lo DENUNCIA con nombre y apellido en vez de reventar
   treinta lineas mas abajo con un undefined.
   ========================================================================= */
(function () {

    if (typeof window.jQuery === 'undefined') {
        console.error('[Solicitudes] Falta jQuery. Revisa que vistas/html/js.php se cargue ANTES que funciones_solicitudes.js en index.php.');
        return;
    }

    var faltan = [];
    if (typeof window.bootstrap       === 'undefined') { faltan.push('Bootstrap (vistas/html/js.php)'); }
    if (typeof jQuery.fn.DataTable    === 'undefined') { faltan.push('DataTables (vistas/html/js.php)'); }
    if (typeof window.Swal            === 'undefined') { faltan.push('SweetAlert2 (vistas/html/js.php)'); }
    if (typeof window.initTablaDatos  !== 'function')  { faltan.push('initTablaDatos (vistas/Clases/Listar.js)'); }
    if (typeof window.initFiltroTabla !== 'function')  { faltan.push('initFiltroTabla (vistas/Clases/Filtro.js)'); }

    if (faltan.length) {
        console.error('[Solicitudes] Falta cargar esto ANTES de funciones_solicitudes.js:\n  - '
                    + faltan.join('\n  - ')
                    + '\nRevisa el orden de las etiquetas <script> al final de vistas/Solicitudes/index.php.');
    }

    jQuery(function () {
        if (!document.getElementById('modalsol')) {
            console.error('[Solicitudes] No esta el modal #modalsol en la pagina. '
                        + 'Revisa que index.php incluya ./formulario_solicitudes.php.');
        }
    });

})();


/* =========================================================================
   HELPERS DE LA GRILLA DE DETALLE (#tabla_datos_solicitudes)
   ========================================================================= */

/* Indice incremental para los name="productos[N][...]". Con el indice fijo en
   0, PHP solo conserva el ultimo producto. */
var filaIndexSol = 0;

/* Ids de lineas que el usuario saco de la grilla y hay que borrar al guardar.

   Se lleva una lista explicita en vez de deducirla en el servidor ("borrar lo
   que no vino en el POST"): asi, si el grid se queda vacio por un error de JS,
   un guardado no borra el detalle entero. */
var detallesEliminadosSol = [];

function tablaSolicitudes() {
    return $.fn.DataTable.isDataTable('#tabla_datos_solicitudes')
        ? $('#tabla_datos_solicitudes').DataTable()
        : null;
}

/* Escapa comillas para que un nombre con " no rompa el atributo value. */
function attrSol(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

/* Las unidades de medida las imprime el formulario en una variable global:
   son el combo de cada linea del detalle y hay que poder armarlas desde JS,
   cuando se agrega una fila. */
function comboUnidad(nombre, elegida) {
    var lista = (typeof window.UNIDADES_SC !== 'undefined' && window.UNIDADES_SC) ? window.UNIDADES_SC : [];
    var html  = '<select class="unidad" name="' + nombre + '">';

    html += '<option value="">—</option>';

    lista.forEach(function (u) {
        html += '<option value="' + attrSol(u.id) + '"'
              + (String(u.id) === String(elegida) ? ' selected' : '')
              + '>' + attrSol(u.texto) + '</option>';
    });

    return html + '</select>';
}

/* Construye una fila del detalle.
   ORDEN DE COLUMNAS: check | codigo | producto | cantidad | unidad
   Tiene que coincidir con el array "columns" del DataTable de abajo.

   El id de la linea viaja en un hidden pegado al checkbox: sin eso, al
   guardar una solicitud existente el controlador manda null, el procedimiento
   entiende "linea nueva" e INSERTA, y el detalle se duplica entero. En una
   fila nueva es '' -> null -> inserta, que es lo correcto. */
function filaSolicitud(d) {
    d = d || {};
    var i = filaIndexSol++;

    var nombreProducto = d.nombre_producto || d.nombre || d.producto || '';

    return [
        '<input type="checkbox" class="fila-check" name="productos[' + i + '][check]">' +
        '<input type="hidden" class="detalle-id" name="productos[' + i + '][codigo_detalle_solicitud]" value="' + attrSol(d.codigo_detalle_solicitud) + '">',
        '<input type="text"   class="codigo"   name="productos[' + i + '][codigo_producto]" value="' + attrSol(d.codigo_producto) + '">',
        '<input type="text"   class="producto" name="productos[' + i + '][producto]" value="' + attrSol(nombreProducto) + '" readonly>',
        '<input type="number" class="cantidad" name="productos[' + i + '][cantidad]" value="' + attrSol(d.cantidad) + '" min="0" step="any">',
        comboUnidad('productos[' + i + '][codigo_unidad]', d.codigo_unidad)
    ];
}

/* Estilos de la grilla de detalle.

   IMPORTANTE: todos los selectores van scopeados a
   #tabla_datos_solicitudes_wrapper. Las clases .dataTables_scrollHead /
   .dataTables_scrollBody las genera DataTables para CUALQUIER tabla con
   scrollY, incluido el listado de atras: sin el prefijo, abrir el modal le
   pinta al listado la cabecera gris y le deja estilos inline que sobreviven
   al cierre. */
var WRAP_DET_SOL = '#tabla_datos_solicitudes_wrapper ';

function estilosTablaSolicitudes() {

    $(WRAP_DET_SOL + '.dataTables_scrollHead th').css({
        'background-color': '#d6d6d6',
        'color': '#000',
        'font-weight': 'bold',
        'text-align': 'center',
        'border': '1px solid #000',
        'padding': '4px 6px'
    });

    $(WRAP_DET_SOL + '.dataTables_scrollHead table th:last-child').css({ 'border-right': '1px solid #000' });

    $(WRAP_DET_SOL + '.dataTables_scrollHead table, ' +
      WRAP_DET_SOL + '.dataTables_scrollBody table').css({
        'border-collapse': 'collapse',
        'width': '100%'
    });

    $(WRAP_DET_SOL + '.dataTables_scrollHead').css({ 'margin-bottom': '0px' });
    $(WRAP_DET_SOL + '.dataTables_scrollBody').css({ 'margin-top': '0px', 'border-top': '0px' });

    $('#tabla_datos_solicitudes tbody td').css({
        'padding': '0',
        'border': '1px solid #888',
        'height': '22px',
        'vertical-align': 'middle'
    });

    $('#tabla_datos_solicitudes input, #tabla_datos_solicitudes select').css({
        'border': 'none',
        'width': '98%',
        'height': '22px',
        'box-sizing': 'border-box',
        'padding': '2px 4px',
        'outline': 'none',
        'font-size': '13px'
    });
}

/* Deja el modal en blanco (cabecera + detalle). */
function limpiarFormularioSolicitudes() {
    var form = document.getElementById('sol_form');
    if (form) { form.reset(); }
    $('#codigo_solicitud').val('');
    $('#numero_sc').val('');
    actualizarBotonEliminarSol();

    var t = tablaSolicitudes();
    if (t) { t.clear().draw(); }
    filaIndexSol = 0;
    detallesEliminadosSol = [];
    $('#sol_form').removeClass('validado');
    pintarAprobaciones(null);

    /* Fecha de hoy por defecto, y la requerida igual.

       form.reset() deja las fechas vacias, y una fecha vacia que llega al
       procedimiento se guarda como 1900-01-01, que es el cero de SQL Server.
       El input type="date" necesita AAAA-MM-DD, no el formato local. */
    var hoy = new Date();
    var mm  = String(hoy.getMonth() + 1).padStart(2, '0');
    var dd  = String(hoy.getDate()).padStart(2, '0');
    var iso = hoy.getFullYear() + '-' + mm + '-' + dd;

    $('#fecha').val(iso);
    $('#fecha_requerida').val(iso);

    /* Una solicitud nueva nace en Borrador. form.reset() repone el value del
       HTML, pero un alta despues de haber abierto una solicitud aprobada
       dejaria "Aprobado" en pantalla si esto no estuviera. */
    $('#estado_txt').val('Borrador');
}


/* =========================================================================
   APERTURA DEL MODAL: UNA SOLA ACCION PENDIENTE

   Si cada apertura registrara su propio one('shown.bs.modal'), un handler que
   no llega a dispararse -porque el modal ya estaba visible, o porque se hizo
   click mientras el anterior se cerraba- queda EN COLA y se ejecuta en la
   apertura siguiente, encima del nuevo: se abre una solicitud distinta a la
   que se clickeo, o el modal sale en blanco.
   ========================================================================= */
var accionModalPendienteSol = null;

function abrirModalSolicitud(accion) {
    var $modal = $('#modalsol');

    if ($modal.hasClass('show')) {          // ya visible -> 'shown' no se repite
        accionModalPendienteSol = null;
        accion();
        return;
    }

    accionModalPendienteSol = accion;       // reemplaza cualquier pendiente anterior
    $modal.modal('show');
}

$(document).on("click", "#btnnuevo", function () {

    limpiarFormularioSolicitudes();
    $('#lbltitulo').html('Nuevo Registro');

    /* Alta: los sellos se ven pero vacios. Todavia no hay nada que auditar, y
       limpiarlos evita que queden los de la solicitud anterior. */
    $('#aud_fecha_alta, #aud_fecha_modificacion, #aud_creada_por, ' +
      '#aud_modificada_por, #aud_fecha_baja').val('');

    /* El DataTable del detalle recien existe despues de 'shown.bs.modal'. */
    abrirModalSolicitud(function () {
        var t = tablaSolicitudes();
        if (!t) { return; }
        t.clear();
        filaIndexSol = 0;
        t.row.add(filaSolicitud()).draw(false);   // una unica fila vacia, solo al dar de alta
        estilosTablaSolicitudes();
        t.columns.adjust().draw(false);
    });
});

/* Resaltado de la fila marcada. */
$(document).on('change', '.fila-check', function () {
    var fila = $(this).closest('tr');
    if ($(this).is(':checked')) { fila.addClass('fila-seleccionada'); }
    else                        { fila.removeClass('fila-seleccionada'); }
});


/* =========================================================================
   LA GRILLA DE DETALLE
   ========================================================================= */
$(document).ready(function () {

    var tabla;

    $('#modalsol').on('shown.bs.modal', function () {

        if (!$.fn.DataTable.isDataTable('#tabla_datos_solicitudes')) {

            tabla = $('#tabla_datos_solicitudes').DataTable({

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
                    { title: "Cantidad" },
                    { title: "Unidad de medida" }
                ],

                columnDefs: [
                    { targets: 0, width: "40px", className: "text-center" },
                    { targets: 1, width: "50px" },
                    { targets: 2, width: "300px" },
                    { targets: 3, width: "100px" },
                    { targets: 4, width: "160px" }
                ],

                buttons: [
                    {
                        text: '➕ Agregar fila',
                        className: 'btn btn-primary btn-sm',
                        action: function () {
                            tabla.row.add(filaSolicitud()).draw(false);
                            estilosTablaSolicitudes();
                            tabla.columns.adjust().draw(false);
                        }
                    },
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
                                if (id !== '' && detallesEliminadosSol.indexOf(id) === -1) {
                                    detallesEliminadosSol.push(id);
                                }
                            });

                            seleccionadas.remove();
                            tabla.draw(false);
                        }
                    }
                ],

                language: { emptyTable: "Sin datos" },

                initComplete: function () { estilosTablaSolicitudes(); }
            });

            estilosTablaSolicitudes();
            tabla.columns.adjust();

        } else {
            tabla.columns.adjust().draw(false);
        }
    });
});

/* Busca el codigo en las demas filas del detalle.

   Se recorre con la API de DataTables y no con un selector del DOM: con
   scrollY la tabla queda partida en dos y un find() no siempre ve todas las
   filas. */
function productoRepetidoEnGrillaSol(codigo, $inputActual) {
    var tabla = tablaSolicitudes();
    if (!tabla) { return false; }

    var repetido = false;

    $(tabla.rows().nodes()).find('input.codigo').each(function () {
        if (this === $inputActual[0]) { return; }   // la fila que se edita no cuenta
        if ($.trim($(this).val() || '') === codigo) { repetido = true; }
    });

    return repetido;
}

/* Al salir de la celda de codigo se busca el nombre del producto. */
$('#tabla_datos_solicitudes').on('keydown blur', 'input.codigo', function (e) {

    if (e.type !== 'blur' && e.keyCode !== 13 && e.keyCode !== 9) { return; }

    var $input = $(this);
    var $row   = $input.closest('tr');
    var codigo = $.trim($input.val() || '');

    /* Un producto una sola vez por solicitud. Se avisa apenas se escribe el
       codigo y no al guardar, asi no se pierde el resto de la carga. El
       servidor y la base tienen el mismo control; este es para que el usuario
       se entere a tiempo. */
    if (codigo !== '' && productoRepetidoEnGrillaSol(codigo, $input)) {
        $input.val('');
        $row.find('td:eq(2) input.producto').val('');
        Swal.fire({
            title: 'Producto repetido',
            text: 'El producto ' + codigo + ' ya esta cargado en otra linea de esta solicitud.',
            icon: 'warning'
        });
        return;
    }

    if (codigo === '') { return; }

    $.ajax({
        url: "../../controladores/solicitudes.php?op=buscar",
        method: 'POST',
        data: { codigo_producto: codigo },
        dataType: 'json',
        success: function (resp) {
            $row.find('td:eq(2) input.producto').val((resp && resp.nombre) ? resp.nombre : 'No encontrado');
        },
        error: function () {
            $row.find('td:eq(2) input.producto').val('Error');
        }
    });
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
function guardarSolicitud(e) {
    e.preventDefault();

    var formData = new FormData(document.getElementById("sol_form"));

    detallesEliminadosSol.forEach(function (id) {
        formData.append('eliminados[]', id);
    });

    /* Bloquear el boton mientras el guardado esta en vuelo: sin esto, dos
       clicks seguidos en un ALTA crean DOS solicitudes -los dos envios llegan
       sin codigo_solicitud-. Se restaura en complete:, que corre tanto si
       salio bien como si fallo; restaurarlo solo en success: dejaria el boton
       muerto ante un error. */
    var $btn = $('#btnguardar');
    var textoBoton = $btn.text();
    $btn.prop('disabled', true).text('Guardando...');

    /* dataType 'json': sin esto, un fatal de PHP -que sale como HTML con
       status 200- entra por success: y el sistema dice "guardada
       correctamente" sin haber guardado nada. Y aun con JSON valido el
       servidor puede estar diciendo que fallo: por eso se mira data.success
       antes de cerrar el modal. */
    $.ajax({
        url: "../../controladores/solicitudes.php?op=guardar",
        type: "POST",
        data: formData,
        contentType: false,
        processData: false,
        dataType: "json",
        complete: function () {
            $btn.prop('disabled', false).text(textoBoton);
        },
        success: function (data) {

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

            $('#modalsol').modal('hide');
            recargarListadoSolicitudes();

            Swal.fire({
                title: 'Solicitud de compra',
                text: 'Guardada correctamente',
                icon: 'success'
            });
        },
        error: function (xhr, status, error) {
            console.error("Error AJAX guardar:", status, error, xhr.responseText);

            var mensaje = 'No se pudo guardar la solicitud.';

            if (xhr.status === 401) {
                mensaje = 'Tu sesion expiro. Volve a iniciar sesion y carga la solicitud de nuevo.';
            } else if (xhr.responseJSON && xhr.responseJSON.error) {
                mensaje = xhr.responseJSON.error;
            } else if (status === 'parsererror') {
                mensaje = 'El servidor respondio algo que no es JSON. Mira la consola para ver que devolvio.';
            }

            Swal.fire({ title: 'Error', text: mensaje, icon: 'error' });
        }
    });
}

/* Enter no guarda: solo guarda el boton.

   Los inputs de la grilla viven dentro de #sol_form y el formulario tiene un
   <button type="submit">. Con esa combinacion el navegador aplica "implicit
   submission": Enter en cualquier campo equivale a apretar Guardar, y eso
   disparaba el guardado a mitad de la carga de productos.

   preventDefault() cancela solo la accion por defecto; el handler de la
   grilla -que usa Enter para buscar el producto- esta ligado a la tabla, que
   es interior, asi que corre ANTES y sigue funcionando igual.

   #btnguardar queda como type="submit" a proposito: es lo que mantiene viva
   la validacion nativa de los campos required. */
function bloquearEnterEnFormularioSol() {
    $("#sol_form").on("keydown", function (e) {
        if (e.key === "Enter" && e.target.tagName !== "TEXTAREA" && e.target.type !== "submit") {
            e.preventDefault();
        }
    });
}

/* Marca el formulario la primera vez que el navegador rechaza un campo.

   Los avisos rojos cuelgan de :invalid, y un <select required> sin elegir
   esta :invalid desde que se abre el modal. Sin esta marca, dar de alta
   mostraria todos los mensajes en rojo de entrada.

   El evento 'invalid' NO burbujea: por eso se escucha en fase de captura y
   con addEventListener, no con jQuery. */
function marcarValidacionAlIntentarGuardarSol() {
    var form = document.getElementById("sol_form");
    if (!form) { return; }
    form.addEventListener('invalid', function () {
        form.classList.add('validado');
    }, true);
}

function initSolicitudes() {
    $("#sol_form").on("submit", function (e) { guardarSolicitud(e); });
    bloquearEnterEnFormularioSol();
    marcarValidacionAlIntentarGuardarSol();
}
initSolicitudes();

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}


/* =========================================================================
   EL LISTADO
   ========================================================================= */

/* Red de seguridad del refresco: si ajax.reload no confirma a tiempo, se
   recarga la pagina entera. En false vuelve a depender solo del refresco
   fino de DataTables. */
var RECARGA_DURA_SOL    = true;
var RECARGA_DURA_SOL_MS = 2500;

var CONFIG_LISTADO_SOLICITUDES = {
    tableId: '#tabla_datos',
    ajaxUrl: '../../controladores/solicitudes.php?op=listar',
    exportTitle: 'Solicitudes de compra',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass: 'solicitud-link',
    linkDataAttr: 'numero_sc'
};

var _recargaDuraProgramadaSol = false;

/* Fecha y hora de los sellos de auditoria, o una raya si no hay dato.

   La raya y no un espacio en blanco: un campo vacio se lee como "todavia no
   cargue esto" y una raya como "no aplica".

   SQL Server devuelve "2026-09-08 19:14:22.000": se corta el milisegundo y se
   da vuelta la fecha, que es como se escribe aca. */
function fechaHoraSol(valor) {
    if (!valor) { return '—'; }

    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }

    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}

/* =========================================================================
   REFRESCO DE LOS COMBOS

   Los <select> de la cabecera los llena PHP una sola vez, al armar la pagina.
   Si alguien da de alta un almacen mientras vos tenes el modulo abierto, ese
   almacen no aparece por mas que abras y cierres el modal: el modal ya esta
   en la pagina. La unica salida era F5, y nada lo explicaba.

   Esto pregunta las firmas de los catalogos -UNA consulta- y solo vuelve a
   pedir el catalogo cuya firma cambio. En el uso normal, que es que no cambio
   nada, el costo es esa unica consulta.

   Si falla no se avisa por pantalla: interrumpir a alguien que estaba
   cargando una solicitud para contarle que no se pudo comprobar si habia un
   almacen nuevo es peor que no decir nada. Queda en la consola.
   ========================================================================= */
/* 2026-09-20: 'estados' ya no esta. El Estado dejo de ser un combo y pasa a
   ser un texto que escribe el circuito, asi que no hay nada que repintar. */
var COMBOS_CATALOGO_SOL = {
    'almacenes': '#codigo_almacen'
};

var firmasCatalogosSol = (function () {
    var el = document.getElementById('modalsol');
    if (!el) { return {}; }
    try {
        return JSON.parse(el.getAttribute('data-firmas-catalogos') || '{}');
    } catch (e) {
        console.error('[Solicitudes] No se pudieron leer las firmas de catalogos:', e);
        return {};
    }
})();

/* Vuelve a armar un <select> conservando lo elegido.

   Lo del valor elegido no es un detalle: esto puede correr con el modal
   abierto en una edicion. Si el valor sigue existiendo se repone; si lo
   dieron de baja, el combo queda en el placeholder y el required obliga a
   elegir de nuevo, que es lo correcto. */
function repintarComboSol(selector, opciones) {
    var $sel = $(selector);
    if (!$sel.length) { return; }

    var elegido      = $sel.val();
    var $placeholder = $sel.find('option[disabled]').first().clone();

    $sel.empty();
    if ($placeholder.length) { $sel.append($placeholder); }

    if (!opciones || !opciones.length) {
        $sel.append($('<option>', { disabled: true, text: '(no hay opciones cargadas)' }));
        return;
    }

    /* $('<option>', {text: ...}) escapa el texto solo. Con .append de una
       cadena armada a mano, un nombre con < o > se interpretaria como HTML. */
    opciones.forEach(function (o) {
        $sel.append($('<option>', { value: o.id, text: o.texto }));
    });

    if (elegido !== null && elegido !== '' && $sel.find('option[value="' + String(elegido).replace(/"/g, '\\"') + '"]').length) {
        $sel.val(elegido);
    }
}

function refrescarCatalogosSiCambiaronSol() {

    $.ajax({
        url: '../../controladores/catalogos.php?op=firmas',
        type: 'get',
        dataType: 'json'
    })
    .done(function (resp) {
        if (!resp || !resp.firmas) { return; }

        var cambiados = [];
        for (var nombre in resp.firmas) {
            if (firmasCatalogosSol[nombre] !== resp.firmas[nombre]) { cambiados.push(nombre); }
        }

        if (!cambiados.length) { return; }

        cambiados.forEach(function (nombre) {
            if (!COMBOS_CATALOGO_SOL[nombre]) { return; }

            $.ajax({
                url: '../../controladores/catalogos.php?op=opciones&catalogo=' + encodeURIComponent(nombre),
                type: 'get',
                dataType: 'json'
            })
            .done(function (r) {
                if (!r || !r.opciones) { return; }
                repintarComboSol(COMBOS_CATALOGO_SOL[nombre], r.opciones);
                firmasCatalogosSol[nombre] = resp.firmas[nombre];
            })
            .fail(function (xhr) {
                console.error('[Solicitudes] No se pudo refrescar el catalogo ' + nombre + ':', xhr.status);
            });
        });
    })
    .fail(function (xhr) {
        console.error('[Solicitudes] No se pudieron comprobar los catalogos:', xhr.status);
    });
}

/* En 'show' y no en 'shown': la consulta viaja mientras corre la animacion. */
$(document).on('show.bs.modal', '#modalsol', refrescarCatalogosSiCambiaronSol);


/* =========================================================================
   PESTANAS DEL MODAL

   Cada boton dice en data-panel que seccion muestra: agregar una tercera es
   agregar el boton y la seccion, sin tocar este codigo. Delegado en document
   porque el modal se destruye y se rehace.
   ========================================================================= */
$(document).on('click', '.tab-solicitudes', function () {
    var $boton = $(this);

    $('.tab-solicitudes').removeClass('activa');
    $boton.addClass('activa');

    $('.tab-solicitudes').each(function () { $('#' + $(this).data('panel')).hide(); });
    $('#' + $boton.data('panel')).show();
});

/* Al abrir siempre se vuelve a la primera pestana. Sin esto, quien dejo
   abierta Auditoria y abre otra solicitud la ve en Auditoria: el formulario
   parece vacio porque los campos estan en la pestana de al lado. */
$(document).on('show.bs.modal', '#modalsol', function () {
    $('.tab-solicitudes').first().trigger('click');
});


$(document).ready(function () {

    /* ERRORES DE DATATABLES

       En 'none' no es "manejar el error", es callarlo: si el endpoint
       devuelve un fatal de PHP en vez de JSON, la tabla se queda con las
       filas que ya tenia y el usuario cree que ese es el resultado. Un filtro
       que miente es peor que uno que falla, porque nadie lo reporta.

       El detalle tecnico va a la consola y el usuario recibe un aviso claro,
       con Swal, que no bloquea la pagina como alert(). */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {

        console.error('[DataTables] ' + message);

        if (_recargaDuraProgramadaSol) { return; }
        if (typeof Swal === 'undefined') { return; }

        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar, '
                + 'asi que lo que ves en pantalla puede no estar actualizado. '
                + 'Volve a intentar; si sigue igual, avisale al administrador.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO_SOLICITUDES);
});

/* Refresco del listado con ajax.reload: recarga solo los datos, conserva el
   scroll y no duplica el menu "Opciones" ni los listeners, que es lo que
   pasaba al volver a llamar initTablaDatos() en cada cierre de modal. */
var _timerRecargaSol = null;

function recargarListadoSolicitudes() {

    clearTimeout(_timerRecargaSol);
    _timerRecargaSol = setTimeout(function () {

        var confirmado = false;
        var vigilante  = null;

        function programarRecargaDura() {
            if (!RECARGA_DURA_SOL) { return; }
            _recargaDuraProgramadaSol = true;
            vigilante = setTimeout(function () {
                if (confirmado) { return; }
                location.reload();
            }, RECARGA_DURA_SOL_MS);
        }

        function confirmar() {
            confirmado = true;
            _recargaDuraProgramadaSol = false;
            clearTimeout(vigilante);
        }

        if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
            initTablaDatos(CONFIG_LISTADO_SOLICITUDES);
            return;
        }

        var t = $('#tabla_datos').DataTable();

        programarRecargaDura();

        try {
            t.ajax.reload(function () { confirmar(); }, false);
        } catch (err) {
            console.error('[Solicitudes] ajax.reload fallo:', err);
            clearTimeout(vigilante);
            if (RECARGA_DURA_SOL) { location.reload(); return; }
            try { t.clear().destroy(); } catch (e2) { /* ya estaba rota */ }
            initTablaDatos(CONFIG_LISTADO_SOLICITUDES);
        }

    }, 120);
}

/* Fallo al cargar una solicitud: se avisa por los DOS canales, siempre.

   - consola: el detalle tecnico, para diagnosticar;
   - pantalla: una frase que le sirva a quien esta usando el sistema.

   El detalle tecnico NUNCA va a la pantalla: no le dice nada a quien lo lee y
   de paso expone como esta hecho el sistema. */
function errorSolicitud(numero, mensajeTecnico, mensajeUsuario) {

    /* numero puede venir como {codigo: N} desde el enlace de la notificacion;
       en ese caso todavia no se sabe el numero para mostrarlo. */
    var etiqueta = (numero && numero.codigo) ? 'N° interno ' + numero.codigo : numero;

    console.error('[Solicitudes ' + etiqueta + '] ' + mensajeTecnico);

    Swal.fire({
        title: 'Solicitud ' + etiqueta,
        text: mensajeUsuario || 'No se pudo cargar la solicitud. Volve a intentar en unos segundos.',
        icon: 'error'
    });
}

/* Carga una solicitud en el modal. Se ejecuta SIEMPRE con el modal ya
   visible, porque el DataTable del detalle solo existe despues de
   'shown.bs.modal'.

   El parametro es el NUMERO SC ('SC-000001'), que es lo que lleva el enlace
   de la grilla: codigo_solicitud tiene estado='NO' y no viaja al navegador. */
function cargarSolicitudEnModal(numero) {

    var tablaDet = tablaSolicitudes();
    if (!tablaDet) {
        errorSolicitud(numero,
            'La tabla de detalle todavia no esta lista (DataTable no inicializado).',
            'No se pudo abrir la solicitud. Cerra esta ventana y volve a intentar.');
        return;
    }

    tablaDet.clear().draw();
    filaIndexSol = 0;
    /* Los borrados pendientes son de la solicitud anterior: si no se limpian
       se mandarian ids ajenos. El DELETE del servidor filtra por
       codigo_solicitud igual, pero mejor no mandarlos. */
    detallesEliminadosSol = [];
    $('#sol_form').removeClass('validado');

    /* numero puede ser el numero ('SC-000001') o {codigo: N}, que es lo que
       trae el enlace de la notificacion. El servidor traduce el codigo a
       numero y responde lo mismo en los dos casos. */
    var pedido = (numero && numero.codigo) ? { codigo_solicitud: numero.codigo }
                                           : { numero_sc: numero };

    $.post("../../controladores/solicitudes.php?op=buscar_2", pedido)
        .done(function (data) {

            var crudo = data;

            if (typeof data === 'string') {
                if ($.trim(data) === '') {
                    errorSolicitud(numero,
                        'buscar_2 devolvio una respuesta vacia.',
                        'No se pudo cargar la solicitud. Volve a intentar en unos segundos.');
                    return;
                }
                try {
                    data = JSON.parse(data);
                } catch (err) {
                    console.error('Respuesta no valida de buscar_2:', crudo);
                    errorSolicitud(numero,
                        'buscar_2 no devolvio JSON. Respuesta cruda en la consola.',
                        'No se pudo cargar la solicitud. Volve a intentar en unos segundos.');
                    return;
                }
            }

            if (data && data.error) {
                /* data.error ya viene redactado para el usuario desde el
                   controlador; data.detalle es el error crudo de SQL Server y
                   se queda en la consola. */
                errorSolicitud(numero,
                    data.error + (data.detalle ? ' | ' + data.detalle : ''),
                    data.error);
                return;
            }

            if (!data || data.codigo_solicitud === undefined || data.codigo_solicitud === null) {
                console.error('buscar_2 respuesta inesperada:', crudo);
                errorSolicitud(numero,
                    'buscar_2 respondio sin cabecera (falta codigo_solicitud).',
                    'No se encontraron los datos de esta solicitud.');
                return;
            }

            $('#codigo_solicitud').val(data.codigo_solicitud);
            $('#numero_sc').val(data.numero_sc);
            actualizarBotonEliminarSol();

            $('#fecha').val(data.fecha);
            $('#fecha_requerida').val(data.fecha_requerida);
            $('#prioridad').val(data.prioridad);
            $('#motivo').val(data.motivo);
            $('#codigo_almacen').val(data.codigo_almacen);
            /* El estado es texto de solo lectura: se muestra el NOMBRE que
               devuelve el procedimiento, no el codigo. */
            $('#estado_txt').val(data.nomesta || '—');
            $('#solicitante').val(data.solicitante);

            /* Auditoria. Son <input disabled>, se escriben con .val(). Nadie
               los manda al servidor: no tienen name. */
            $('#aud_fecha_alta').val(fechaHoraSol(data.fecha_alta));
            $('#aud_creada_por').val(data.creada_por || '—');
            $('#aud_fecha_modificacion').val(fechaHoraSol(data.fecha_modificacion));
            $('#aud_modificada_por').val(data.modificada_por || '—');
            $('#aud_fecha_baja').val(fechaHoraSol(data.fecha_baja));

            pintarAprobaciones(data);

            var detalles = data.detalles || [];

            detalles.forEach(function (d) { tablaDet.row.add(filaSolicitud(d)); });

            tablaDet.draw(false);
            estilosTablaSolicitudes();
            tablaDet.columns.adjust().draw(false);

            /* Red de seguridad: si el procedimiento no trajo el nombre del
               producto, la columna Producto queda vacia. Se pide a op=buscar,
               el mismo endpoint que usa el grid al escribir un codigo a mano.
               Se agrupa por codigo: si el mismo producto aparece en varias
               filas se pide UNA sola vez. */
            var pendientes = {};

            $(tablaDet.rows().nodes()).each(function () {
                var $fila     = $(this);
                var $producto = $fila.find('input.producto');
                var cod       = $.trim($fila.find('input.codigo').val() || '');

                if (cod === '' || $.trim($producto.val() || '') !== '') { return; }

                if (!pendientes[cod]) { pendientes[cod] = []; }
                pendientes[cod].push($producto);
            });

            Object.keys(pendientes).forEach(function (cod) {
                $.post("../../controladores/solicitudes.php?op=buscar", { codigo_producto: cod })
                    .done(function (resp) {
                        if (typeof resp === 'string') {
                            try { resp = JSON.parse(resp); } catch (err) { return; }
                        }
                        if (!resp || !resp.nombre) { return; }

                        pendientes[cod].forEach(function ($input) { $input.val(resp.nombre); });
                    });
            });
        })
        .fail(function (jqXHR, textStatus, errorThrown) {
            /* La sesion vencida es el caso mas comun y tiene arreglo concreto:
               conviene decirlo, no esconderlo bajo "error de comunicacion". */
            var avisoUsuario = (jqXHR.status === 401)
                ? 'Tu sesion expiro. Volve a iniciar sesion.'
                : 'Se perdio la conexion con el servidor. Revisa tu conexion y volve a intentar.';

            errorSolicitud(numero,
                'Fallo la peticion a buscar_2: ' + jqXHR.status + ' ' + textStatus + ' ' + errorThrown,
                avisoUsuario);
        });
}

/* Abrir una solicitud desde la grilla. */
$(document).on('click', '#tabla_datos .solicitud-link', function (e) {
    e.preventDefault();

    var $link  = $(this);
    var numero = $link.data('id');

    if (numero === undefined || numero === null || numero === '' || numero === 'undefined') {
        numero = $link.text();
    }

    numero = $.trim(String(numero));

    if (numero === '' || numero === 'undefined') {
        console.error('No se pudo determinar el numero de solicitud del enlace', $link[0]);
        Swal.fire({
            title: 'Solicitud de compra',
            text: 'No se pudo determinar el número de la solicitud seleccionada.',
            icon: 'warning'
        });
        return;
    }

    $('#lbltitulo').html('Editar Registro');

    abrirModalSolicitud(function () { cargarSolicitudEnModal(numero); });
});

/* Muestra el boton Eliminar solo cuando hay una solicitud abierta.

   En un alta no hay nada que borrar, y un boton rojo visible sobre un
   formulario vacio invita a apretarlo. Se llama en los dos momentos en que
   #codigo_solicitud cambia: al limpiar el formulario y al cargar una
   solicitud. No alcanza con hacerlo al abrir el modal, porque los datos
   llegan despues, por ajax. */
function actualizarBotonEliminarSol() {
    var hay = $.trim(String($('#codigo_solicitud').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}

/* =========================================================================
   ELIMINAR UNA SOLICITUD

   El boton vive en el PIE DEL FORMULARIO, al lado de Guardar, no en una
   columna de la grilla: se borra la solicitud que se esta mirando, despues de
   haberla abierto y visto.

   Que sea baja logica o borrado real lo decide dbo.configuracion, no este JS.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_solicitud').val() || ''));
    var numero = $.trim(String($('#numero_sc').val() || '')) || codigo;

    if (codigo === '') {
        console.error('[Solicitudes] Eliminar sin codigo de solicitud cargado.');
        return;
    }

    Swal.fire({
        title: 'Eliminar',
        text: '¿Desea eliminar la solicitud ' + numero + '?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, eliminar',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/solicitudes.php?op=eliminar',
            type: 'post',

            /* El token viaja tambien en el borrado: es una escritura y el
               servidor la rechaza sin el. Se lee del hidden del formulario,
               que esta en la pagina aunque el modal nunca se haya abierto. */
            data: {
                codigo_solicitud: codigo,
                csrf: $('#sol_form input[name=csrf]').val()
            },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({
                    title: 'Solicitud de compra',
                    text: (data && data.error) ? data.error : 'No se pudo eliminar.',
                    icon: 'error'
                });
                return;
            }

            /* El refresco va DESPUES de la confirmacion: mandar el borrado y
               recargar en la linea siguiente hace que el refresco gane la
               carrera y la fila borrada siga apareciendo. */
            $('#modalsol').modal('hide');
            recargarListadoSolicitudes();
            Swal.fire({ title: 'Solicitud de compra', text: 'Registro eliminado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar la solicitud.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Solicitudes] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Solicitud de compra', text: msg, icon: 'error' });
        });
    });
});


$(document).ready(function () {

    /* Este listener se registra DESPUES del que crea el DataTable del
       detalle, asi que cuando corre la accion pendiente la tabla ya existe. */
    $('#modalsol').on('shown.bs.modal', function () {
        var accion = accionModalPendienteSol;
        accionModalPendienteSol = null;
        if (typeof accion === 'function') { accion(); }
    });

    /* Al cerrar: limpiar y refrescar SIEMPRE, sin importar como se cerro
       (guardar, X, Esc o click fuera).

       Se engancha 'hide' Y 'hidden': si 'hidden' no llega -transicion
       interrumpida, otro script que quita la clase a mano- el refresco igual
       ocurre. El debounce hace que las dos llamadas terminen en una sola
       peticion.

       La limpieza va en su propio try: si lanza, la linea del refresco no
       llegaria a ejecutarse y el listado se quedaria viejo sin ninguna
       senal. */
    $('#modalsol').on('hide.bs.modal', function () {
        recargarListadoSolicitudes();
    });

    $('#modalsol').on('hidden.bs.modal', function () {

        accionModalPendienteSol = null;

        try {
            limpiarFormularioSolicitudes();
        } catch (err) {
            console.error('[Solicitudes] limpiarFormularioSolicitudes fallo:', err);
        }

        recargarListadoSolicitudes();
    });
});

/* =========================================================================
   EL CIRCUITO DE APROBACION

   Quien puede hacer que lo decide el SERVIDOR y viene en la respuesta de
   buscar_2 (es_mia, puede_responder, estado_aprobacion). Aca solo se muestra
   o se esconde: los procedimientos vuelven a comprobar todo antes de
   escribir, asi que esconder un boton es comodidad, no seguridad.
   ========================================================================= */

/* Lo ultimo que dijo el servidor sobre la solicitud abierta. */
var _circuito = null;

var ETIQUETA_ESTADO = {
    'BORRADOR':      { texto: 'En borrador, todavia no se envio',  clase: 'tw-text-gray-600' },
    'EN_APROBACION': { texto: 'Esperando aprobacion',              clase: 'tw-text-blue-600' },
    'APROBADA':      { texto: 'Aprobada',                          clase: 'tw-text-green-700' },
    'RECHAZADA':     { texto: 'Rechazada',                         clase: 'tw-text-red-700' }
};

function pintarAprobaciones(data) {

    _circuito = data;

    var $cuerpo = $('#tabla_aprobaciones tbody');
    var $estado = $('#aprob_estado');

    $cuerpo.empty();
    $estado.empty();

    if (!data) { actualizarBotonesAprobacion(); return; }

    var e = ETIQUETA_ESTADO[data.estado_aprobacion] || ETIQUETA_ESTADO['BORRADOR'];
    var texto = e.texto;

    if (data.estado_aprobacion === 'EN_APROBACION' && data.nivel_actual) {
        texto += ' en el nivel ' + data.nivel_actual;
    }

    $estado.append($('<span>', { 'class': 'tw-font-semibold ' + e.clase, text: texto }));

    var filas = data.aprobaciones || [];

    if (!filas.length) {
        $cuerpo.append($('<tr>').append($('<td>', {
            colspan: 6, 'class': 'text-muted',
            text: 'Todavia no paso por ningun nivel.'
        })));
        actualizarBotonesAprobacion();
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
        $tr.append($('<td>', { text: fechaHoraSol(f.fecha_respuesta) }));
        $tr.append($('<td>', { text: f.comentario || '' }));

        $cuerpo.append($tr);
    });

    actualizarBotonesAprobacion();
}

/* Que botones se ven.

   - Enviar: al dueño, y solo si esta en borrador o se la rechazaron.
   - Aprobar / Rechazar: a quien tiene el rol del nivel donde esta parada.
     Nunca al dueño: nadie aprueba lo suyo. */
function actualizarBotonesAprobacion() {
    var d = _circuito;

    if (!d || !d.codigo_solicitud) {
        $('#btnenviar, #btnaprobar, #btnrechazar, #btngenerarOC').hide();
        return;
    }

    /* "Generar orden de compra". Tres condiciones, y las tres las decide el
       SERVIDOR:

         - la solicitud esta APROBADA;
         - todavia no genero ninguna orden;
         - quien esta mirando es del departamento de compras.

       Lo tercero es criterio de negocio: elegir proveedor y negociar precios
       es trabajo del comprador, no del que pidio ni del que aprobo. Esconder
       el boton NO es la garantia: GuardarActualizarCompra vuelve a comprobar
       el rol antes de insertar.

       Si ya genero, en vez del boton se dice cual es -mas util que un boton
       que va a fallar-, y eso se muestra a todos, no solo a compras: al que
       pidio le interesa saber que su solicitud ya se convirtio en orden. */
    var yaGenerada = !!d.oc_generada;

    $('#btngenerarOC').toggle(d.estado_aprobacion === 'APROBADA'
                              && !yaGenerada
                              && d.es_de_compras === true);

    if (yaGenerada) {
        $('#aprob_estado').append($('<div>', {
            'class': 'tw-mt-2 tw-text-sm tw-text-gray-600 dark:tw-text-gray-400',
            text: 'Ya genero la orden de compra ' + d.oc_generada + '.'
        }));
    } else if (d.estado_aprobacion === 'APROBADA' && d.es_de_compras !== true) {
        /* Sin esto, una solicitud aprobada se ve igual que antes y nadie
           entiende por que no pasa nada mas. */
        $('#aprob_estado').append($('<div>', {
            'class': 'tw-mt-2 tw-text-sm tw-text-gray-600 dark:tw-text-gray-400',
            text: 'Aprobada. La orden de compra la genera el departamento de compras.'
        }));
    }

    var puedeEnviar = d.es_mia === true &&
        (d.estado_aprobacion === 'BORRADOR' || d.estado_aprobacion === 'RECHAZADA');

    $('#btnenviar').toggle(puedeEnviar);
    $('#btnaprobar').toggle(d.puede_responder === true);
    $('#btnrechazar').toggle(d.puede_responder === true);

    /* Con la solicitud en el circuito no se puede seguir editando: lo que
       aprobo el nivel 1 tiene que ser lo que ve el nivel 2. */
    var bloqueada = (d.estado_aprobacion === 'EN_APROBACION' || d.estado_aprobacion === 'APROBADA');
    $('#sol_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', bloqueada);
    $('#btnguardar').toggle(!bloqueada);
    $('#btneliminar').toggle(!bloqueada && $.trim(String($('#codigo_solicitud').val() || '')) !== '');
}

/* La pestana Aprobaciones solo cuando la solicitud existe. */
function actualizarPestanaAprobaciones() {
    var hay  = $.trim(String($('#codigo_solicitud').val() || '')) !== '';
    var $tab = $('#nav_solicitudes [data-panel="bloque_aprobaciones"]');
    $tab.toggle(hay);

    if (!hay && $tab.hasClass('activa')) {
        $('#nav_solicitudes .tab-solicitudes').first().trigger('click');
    }
}
$(document).on('shown.bs.modal', '#modalsol', actualizarPestanaAprobaciones);
$(document).ajaxComplete(actualizarPestanaAprobaciones);

/* Vuelve a leer la solicitud despues de responder: el estado, el historial y
   los botones salen todos de la misma respuesta, asi no hay dos verdades. */
function recargarCircuito() {
    var numero = $.trim(String($('#numero_sc').val() || ''));
    if (numero === '') { return; }
    cargarSolicitudEnModal(numero);
}


/* =========================================================================
   SWEETALERT DENTRO DEL MODAL

   Sintoma: al rechazar, el campo "Motivo del rechazo" no dejaba escribir.

   Causa: el modal de Bootstrap tiene un atrapa-foco. Mientras esta abierto,
   cualquier elemento que reciba el foco FUERA del modal se lo devuelve al
   modal al instante. SweetAlert2, por defecto, se cuelga de <body>, o sea
   fuera del modal: el input recibia el foco y lo perdia en el mismo tick, y
   el teclado no llegaba nunca.

   No se toca el atrapa-foco de Bootstrap -es lo que hace que el modal sea
   accesible, y apagarlo con APIs privadas se rompe con cada version-. Lo que
   se hace es colgar el SweetAlert DENTRO del modal con target: asi el foco
   nunca sale y no hay nada que atrapar.

   didOpen ademas enfoca el input explicitamente, para poder escribir sin
   tener que hacerle click primero.
   ========================================================================= */
function swalEnModal(opciones) {
    var modal = document.getElementById('modalsol');

    var conf = $.extend({}, opciones);

    /* Si el modal no esta en la pagina -o todavia no se abrio-, se usa el
       comportamiento normal de SweetAlert. */
    if (modal) { conf.target = modal; }

    var didOpenOriginal = conf.didOpen;

    conf.didOpen = function (popup) {
        var input = Swal.getInput();
        if (input) { input.focus(); }
        if (typeof didOpenOriginal === 'function') { didOpenOriginal(popup); }
    };

    return Swal.fire(conf);
}

$(document).on('click', '#btnenviar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_solicitud').val() || ''));
    if (codigo === '') { return; }

    swalEnModal({
        title: 'Enviar a aprobación',
        text: 'Una vez enviada no vas a poder editarla hasta que te respondan. ¿Seguimos?',
        icon: 'question',
        showCancelButton: true,
        confirmButtonText: 'Sí, enviar',
        cancelButtonText: 'No'
    }).then(function (r) {
        if (!r.value) { return; }

        $.ajax({
            url: '../../controladores/solicitudes.php?op=enviar_aprobacion',
            type: 'post',
            data: { codigo_solicitud: codigo, csrf: $('#sol_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Solicitud de compra',
                    text: (data && data.error) ? data.error : 'No se pudo enviar.', icon: 'error' });
                return;
            }
            recargarCircuito();
            recargarListadoSolicitudes();
            Swal.fire({ title: 'Enviada', text: 'La solicitud está esperando aprobación.', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo enviar la solicitud.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            Swal.fire({ title: 'Solicitud de compra', text: msg, icon: 'error' });
        });
    });
});

function responderAprobacion(resultado, comentario) {

    var codigo = $.trim(String($('#codigo_solicitud').val() || ''));
    if (codigo === '') { return; }

    $.ajax({
        url: '../../controladores/solicitudes.php?op=responder_aprobacion',
        type: 'post',
        data: {
            codigo_solicitud: codigo,
            resultado: resultado,
            comentario: comentario || '',
            csrf: $('#sol_form input[name=csrf]').val()
        },
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Solicitud de compra',
                text: (data && data.error) ? data.error : 'No se pudo registrar la respuesta.',
                icon: 'error' });
            return;
        }

        /* Se cierra el modal: quien aprueba o rechaza ya termino con esta
           solicitud, y dejarla abierta solo invita a volver a apretar. */
        $('#modalsol').modal('hide');
        recargarListadoSolicitudes();

        var dice = data.estado_aprobacion === 'APROBADA'  ? 'La solicitud quedó aprobada.'
                 : data.estado_aprobacion === 'RECHAZADA' ? 'La solicitud volvió al solicitante.'
                 : 'Pasó al nivel ' + data.nivel_actual + '.';

        Swal.fire({ title: 'Listo', text: dice, icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo registrar la respuesta.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        Swal.fire({ title: 'Solicitud de compra', text: msg, icon: 'error' });
    });
}

$(document).on('click', '#btnaprobar', function (e) {
    e.preventDefault();

    swalEnModal({
        title: 'Aprobar',
        input: 'text',
        inputLabel: 'Comentario (opcional)',
        icon: 'question',
        showCancelButton: true,
        confirmButtonText: 'Aprobar',
        cancelButtonText: 'Cancelar'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }
        responderAprobacion('APROBADA', r.value);
    });
});

$(document).on('click', '#btnrechazar', function (e) {
    e.preventDefault();

    /* El motivo es obligatorio: sin el, el solicitante no sabe que corregir.
       Se valida aca y tambien en el servidor y en el procedimiento. */
    swalEnModal({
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
        responderAprobacion('RECHAZADA', r.value);
    });
});


/* =========================================================================
   ABRIR UNA SOLICITUD DESDE LA NOTIFICACION

   El enlace de la campana trae ?solicitud=<codigo interno>. Se abre el modal
   y se carga esa solicitud, igual que si se hubiera hecho click en la grilla.

   Se hace al cargar la pagina y una sola vez: despues se limpia el parametro
   de la barra de direcciones con replaceState, asi un F5 no vuelve a abrir el
   modal encima de lo que el usuario este haciendo.
   ========================================================================= */
$(document).ready(function () {

    var params = new URLSearchParams(window.location.search);
    var codigo = params.get('solicitud');

    if (!codigo || !/^\d+$/.test(codigo)) { return; }

    /* Sacar el parametro antes de abrir: si algo falla, el usuario recarga y
       no queda atrapado en un modal que no carga. */
    if (window.history && window.history.replaceState) {
        params.delete('solicitud');
        var limpia = window.location.pathname + (params.toString() ? '?' + params.toString() : '');
        window.history.replaceState({}, '', limpia);
    }

    $('#lbltitulo').html('Editar Registro');

    abrirModalSolicitud(function () {
        cargarSolicitudEnModal({ codigo: codigo });
    });
});


/* =========================================================================
   LA PESTANA AUDITORIA, SOLO CUANDO HAY ALGO QUE AUDITAR

   En un alta los cinco campos salen vacios: son los sellos de lo que paso y
   todavia no paso nada. Se oculta la PESTANA y no los campos: una solapa
   vacia es peor.
   ========================================================================= */
function actualizarPestanaAuditoriaSol() {
    var hay  = $.trim(String($('#codigo_solicitud').val() || '')) !== '';
    var $tab = $('#nav_solicitudes [data-panel="bloque_auditoria"]');
    $tab.toggle(hay);

    /* Si estabas parado en Auditoria y abris un alta, la pestana desaparece:
       hay que volver a la primera o el formulario se ve vacio. */
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_solicitudes .tab-solicitudes').first().trigger('click');
    }
}
$(document).on('shown.bs.modal', '#modalsol', actualizarPestanaAuditoriaSol);
$(document).ajaxComplete(actualizarPestanaAuditoriaSol);
$(document).on('click', '#btnnuevo', function () {
    setTimeout(actualizarPestanaAuditoriaSol, 0);
});


/* =========================================================================
   GENERAR LA ORDEN DE COMPRA

   No crea nada aca: lleva al formulario de Compras con el codigo de la
   solicitud en la URL, y alla se abre un alta ya cargada con los productos y
   las cantidades. La orden recien existe cuando el comprador completa
   proveedor, moneda, centro de costo y precios y le da Guardar.

   Es a proposito que no se cree sola: dbo.Compras exige proveedor, moneda y
   centro de costo, y el detalle exige precio. Nada de eso lo sabe una
   solicitud, asi que una orden generada automaticamente naceria incompleta y
   quedaria dando vueltas en el listado sin que nadie sepa si esta viva.
   ========================================================================= */
$(document).on('click', '#btngenerarOC', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_solicitud').val() || ''));
    if (codigo === '') { return; }

    swalEnModal({
        title: 'Generar la orden de compra',
        html: 'Se va a abrir una orden nueva con los productos y las cantidades de esta solicitud.<br><br>' +
              'Vas a tener que completar el proveedor, la moneda, el centro de costo y los precios antes de guardarla.',
        icon: 'question',
        showCancelButton: true,
        confirmButtonText: 'Continuar',
        cancelButtonText: 'Cancelar'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }
        window.location.href = '../Compras/index.php?desde_solicitud=' + encodeURIComponent(codigo);
    });
});
