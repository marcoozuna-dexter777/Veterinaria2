/* =========================================================================
   RECEPCION DE MERCADERIAS - JS del modulo

   Mas chico que Compras y Solicitud a proposito:

     - el detalle NO es un DataTable: las filas no se agregan ni se sacan,
       vienen de la OC. Es una tabla comun donde solo se escribe cuanto llego
       y, si el producto lo pide, lote y vencimiento;
     - una recepcion NO se edita. Abrir una que ya existe la muestra de solo
       lectura, con el boton Anular.

   Las reglas de verdad -no recibir mas de lo pendiente, lote y vencimiento
   donde el producto los pide, que la OC este aprobada- estan en el
   procedimiento GuardarRecepcion. Lo que se controla aca es para avisar
   antes del viaje, no para reemplazarlo.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML del modal (formulario_recepcion.php).
   ========================================================================= */

var URL_REC = '../../controladores/recepciones.php';

var CONFIG_LISTADO_RECEPCIONES = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_REC + '?op=listar',
    exportTitle: 'Recepciones de mercaderias',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass: 'recepcion-link',
    linkDataAttr: 'numero_rm'
};

/* Escapa para meter un valor dentro de un atributo value="". */
function attrRec(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

/* "2026-09-20 17:17:39.283" -> "20/09/2026 17:17". */
function fechaHoraRec(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISO() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0') + '-' + String(h.getDate()).padStart(2, '0');
}

/* SweetAlert colgado DENTRO del modal: el atrapa-foco de Bootstrap le roba el
   foco a todo lo que este fuera, y un prompt afuera no deja escribir. Es el
   mismo helper que usan Compras y Solicitud. */
function swalEnModalRec(opciones) {
    var modal = document.getElementById('modalrec');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return Swal.fire(conf);
}


/* =========================================================================
   LISTADO
   ========================================================================= */
$(document).ready(function () {

    /* Cualquier error de DataTables -JSON roto, columnas de menos- se avisa y
       se manda el detalle a la consola. Con errMode en 'none' se callaba y la
       grilla mostraba datos viejos como si fueran los actuales. */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar. Volve a intentar; si sigue igual, avisale al administrador.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO_RECEPCIONES);
});

function recargarListadoRecepciones() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_RECEPCIONES);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalrec', recargarListadoRecepciones);


/* =========================================================================
   PESTANAS
   ========================================================================= */
$(document).on('click', '.tab-recepcion', function () {
    var $b = $(this);
    $('.tab-recepcion').removeClass('activa').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $b.addClass('activa');
    $('#' + $b.data('panel')).show();
});


/* =========================================================================
   DIBUJO DE LOS RENGLONES
   ========================================================================= */

/* Modo ALTA: lo que falta recibir de la OC. La columna "Recibido" arranca
   con TODO lo pendiente -lo normal es que llegue completo- y se corrige lo
   que no. Los renglones que ya llegaron completos se muestran en gris y sin
   campo: no hay nada que recibir. */
function pintarLineasAlta(lineas) {
    var $tb = $('#tabla_lineas_rec tbody').empty();
    $('#tabla_lineas_rec [data-solo-alta]').show();

    if (!lineas || !lineas.length) {
        $tb.append('<tr><td colspan="7" class="text-muted">La orden no tiene productos.</td></tr>');
        return;
    }

    lineas.forEach(function (l, i) {
        var $tr = $('<tr>', { 'data-linea': l.codigo_detalle_compra });
        var completo = l.cantidad_pendiente <= 0;

        $tr.append($('<td>', { text: (l.nombre_producto || ('Producto ' + l.codigo_producto)) }));
        $tr.append($('<td>', { 'class': 'text-end', text: l.cantidad_pedida }));
        $tr.append($('<td>', { 'class': 'text-end', text: l.cantidad_recibida }));
        $tr.append($('<td>', { 'class': 'text-end fw-semibold', text: l.cantidad_pendiente }));

        if (completo) {
            $tr.addClass('text-muted');
            $tr.append($('<td>', { 'class': 'text-end', text: 'completo' }));
            $tr.append($('<td>'), $('<td>'));
            $tb.append($tr);
            return;
        }

        var base = 'lineas[' + i + ']';

        $tr.append($('<td>').append(
            '<input type="hidden" name="' + base + '[codigo_detalle_compra]" value="' + attrRec(l.codigo_detalle_compra) + '">' +
            '<input type="number" class="form-control form-control-sm text-end cant-rec" min="0" step="1"' +
            ' max="' + attrRec(l.cantidad_pendiente) + '" data-pendiente="' + attrRec(l.cantidad_pendiente) + '"' +
            ' name="' + base + '[cantidad]" value="' + attrRec(l.cantidad_pendiente) + '">'));

        /* Lote y vencimiento solo si el producto los pide. Si no, una raya:
           un campo que no se usa invita a llenarlo con cualquier cosa. */
        $tr.append($('<td>').append(l.requiere_lote
            ? '<input type="text" class="form-control form-control-sm lote-rec" maxlength="50" required' +
              ' name="' + base + '[numero_lote]" placeholder="Lote">'
            : '<span class="text-muted">—</span>'));

        $tr.append($('<td>').append(l.requiere_vencimiento
            ? '<input type="date" class="form-control form-control-sm venc-rec" required' +
              ' name="' + base + '[fecha_vencimiento]">'
            : '<span class="text-muted">—</span>'));

        $tb.append($tr);
    });
}

/* Modo LECTURA: lo que se recibio en una recepcion que ya existe. */
function pintarLineasLectura(detalles) {
    var $tb = $('#tabla_lineas_rec tbody').empty();
    $('#tabla_lineas_rec [data-solo-alta]').hide();

    (detalles || []).forEach(function (d) {
        var $tr = $('<tr>');
        $tr.append($('<td>', { text: d.nombre_producto || ('Producto ' + d.codigo_producto) }));
        $tr.append($('<td>', { 'class': 'text-end', text: d.cantidad_pedida }));
        $tr.append($('<td>', { 'class': 'text-end fw-semibold', text: d.cantidad }));
        $tr.append($('<td>', { text: d.numero_lote || '—' }));
        $tr.append($('<td>', { text: d.fecha_vencimiento ? fechaHoraRec(d.fecha_vencimiento) : '—' }));
        $tb.append($tr);
    });

    if (!detalles || !detalles.length) {
        $tb.append('<tr><td colspan="5" class="text-muted">Sin renglones.</td></tr>');
    }
}


/* =========================================================================
   ALTA
   ========================================================================= */
function limpiarFormularioRecepcion() {
    var f = document.getElementById('rec_form');
    if (f) { f.reset(); }

    $('#codigo_recepcion').val('');
    $('#numero_rm').val('');
    $('#proveedor_txt').val('');
    $('#fecha').val(hoyISO());
    $('#aviso_anulada').hide();
    $('#rec_form').removeClass('validado');

    /* Alta: todo editable, sin Anular, sin Auditoria. */
    $('#rec_form').find('input, select').not('[name=csrf], #numero_rm, #proveedor_txt').prop('disabled', false);
    $('#btnguardar').show();
    $('#btnanular').hide();
    $('[data-panel="rec_auditoria"]').hide();
    $('.tab-recepcion').first().trigger('click');

    $('#tabla_lineas_rec tbody').html(
        '<tr><td colspan="7" class="text-muted">Elegí una orden de compra para ver sus productos.</td></tr>');
    $('#tabla_lineas_rec [data-solo-alta]').show();
}

/* Llena el combo con las OC que todavia se pueden recibir. Se pide cada vez
   que se abre el alta: la lista cambia con cada recepcion que se registra. */
function cargarOrdenesPendientes(preseleccion) {
    var $sel = $('#codigo_compras');
    $sel.find('option').not('[disabled]').remove();

    return $.post(URL_REC + '?op=ordenes_pendientes', {}, null, 'json')
        .done(function (data) {
            var ordenes = (data && data.ordenes) || [];

            if (!ordenes.length) {
                $sel.append($('<option>', { disabled: true, text: '(no hay ordenes aprobadas pendientes de recibir)' }));
                return;
            }

            ordenes.forEach(function (o) {
                var texto = o.numero_oc + ' - ' + (o.nomprov || 'sin proveedor')
                          + (o.estado_recepcion === 'PARCIAL' ? '  (recibida en parte)' : '');
                $sel.append($('<option>', { value: o.codigo_compras, text: texto }));
            });

            if (preseleccion) {
                if ($sel.find('option[value="' + preseleccion + '"]').length) {
                    $sel.val(String(preseleccion)).trigger('change');
                } else {
                    Swal.fire({ title: 'Recepción',
                        text: 'Esa orden no se puede recibir: no está aprobada o ya se recibió completa.',
                        icon: 'info' });
                }
            }
        })
        .fail(function (xhr) {
            console.error('[Recepcion] ordenes_pendientes:', xhr.status, xhr.responseText);
            Swal.fire({ title: 'Recepción', text: 'No se pudieron leer las órdenes pendientes.', icon: 'error' });
        });
}

/* Al elegir la OC: sus renglones pendientes, el proveedor y el deposito. */
$(document).on('change', '#codigo_compras', function () {
    var codigo = $(this).val();
    if (!codigo || $('#codigo_recepcion').val() !== '') { return; }

    $('#tabla_lineas_rec tbody').html('<tr><td colspan="7" class="text-muted">Cargando…</td></tr>');

    $.post(URL_REC + '?op=pendiente', { codigo_compras: codigo }, null, 'json')
        .done(function (data) {
            if (!data || data.success !== true) {
                $('#tabla_lineas_rec tbody').empty();
                Swal.fire({ title: 'Recepción', text: (data && data.error) || 'No se pudo leer la orden.', icon: 'error' });
                return;
            }
            $('#proveedor_txt').val(data.nomprov || '');

            /* El deposito arranca con el almacen de la OC; se puede cambiar. */
            if (data.codigo_almacen) { $('#codigo_almacen').val(String(data.codigo_almacen)); }

            pintarLineasAlta(data.lineas);
        })
        .fail(function (xhr) {
            console.error('[Recepcion] pendiente:', xhr.status, xhr.responseText);
            $('#tabla_lineas_rec tbody').empty();
            Swal.fire({ title: 'Recepción', text: 'No se pudo leer la orden de compra.', icon: 'error' });
        });
});

/* No dejar escribir mas que lo pendiente: el procedimiento lo rechaza igual,
   esto es para que el aviso llegue mientras se tipea y no despues. */
$(document).on('input', '.cant-rec', function () {
    var max = parseInt($(this).data('pendiente'), 10);
    var v   = parseInt($(this).val(), 10);
    $(this).toggleClass('is-invalid', !isNaN(v) && (v < 0 || v > max));

    /* Lote y vencimiento son obligatorios solo en los renglones que SI
       llegaron. Un renglon en 0 no se registra, y exigirle lote bloquearia
       el formulario por algo que no se esta recibiendo. */
    var llega = !isNaN(v) && v > 0;
    $(this).closest('tr').find('.lote-rec, .venc-rec').prop('required', llega);
});

function abrirAltaRecepcion(codigoCompraPreseleccionada) {
    limpiarFormularioRecepcion();
    $('#lbltitulo').html('Nueva Recepción');
    $('#modalrec').modal('show');
    cargarOrdenesPendientes(codigoCompraPreseleccionada);
}

$(document).on('click', '#btnnuevo', function () {
    abrirAltaRecepcion(null);
});

$(document).on('submit', '#rec_form', function (e) {
    e.preventDefault();

    /* Mirando una recepcion existente no hay nada que guardar. */
    if ($('#codigo_recepcion').val() !== '') { return; }

    var form = this;
    $(form).addClass('validado');

    if (!form.checkValidity()) {
        form.reportValidity();
        return;
    }

    var algunaCantidad = false, excedida = false;
    $('.cant-rec').each(function () {
        var v = parseInt($(this).val(), 10), max = parseInt($(this).data('pendiente'), 10);
        if (!isNaN(v) && v > 0) { algunaCantidad = true; }
        if (!isNaN(v) && v > max) { excedida = true; }
    });

    if (excedida) {
        Swal.fire({ title: 'Recepción', text: 'Hay cantidades mayores a lo pendiente. No se puede recibir más de lo que pidió la orden.', icon: 'warning' });
        return;
    }
    if (!algunaCantidad) {
        Swal.fire({ title: 'Recepción', text: 'Cargá al menos una cantidad recibida.', icon: 'warning' });
        return;
    }

    var $btn = $('#btnguardar');
    var texto = $btn.text();
    $btn.prop('disabled', true).text('Guardando...');

    $.ajax({
        url: URL_REC + '?op=guardar',
        type: 'POST',
        data: $(form).serialize(),
        dataType: 'json'
    })
    .always(function () { $btn.prop('disabled', false).text(texto); })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'No se registró', text: (data && data.error) || 'El servidor no confirmó la recepción.', icon: 'error' });
            return;
        }
        $('#modalrec').modal('hide');

        var dice = data.estado_recepcion === 'RECIBIDA'
            ? 'La orden quedó recibida completa.'
            : 'La orden quedó recibida en parte: todavía falta mercadería.';

        Swal.fire({ title: 'Recepción ' + (data.numero_rm || ''), text: dice, icon: 'success' });
    })
    .fail(function (xhr) {
        console.error('[Recepcion] guardar:', xhr.status, xhr.responseText);
        var msg = 'No se pudo registrar la recepción.';
        if (xhr.status === 401) { msg = 'Tu sesión expiró. Volvé a iniciar sesión.'; }
        else if (xhr.responseJSON && xhr.responseJSON.error) { msg = xhr.responseJSON.error; }
        Swal.fire({ title: 'No se registró', text: msg, icon: 'error' });
    });
});


/* =========================================================================
   LECTURA: abrir una recepcion que ya existe
   ========================================================================= */
function cargarRecepcionEnModal(numero) {
    $.post(URL_REC + '?op=buscar', { numero_rm: numero }, null, 'json')
        .done(function (d) {
            if (!d || d.error) {
                Swal.fire({ title: 'Recepción', text: (d && d.error) || 'No se pudo leer la recepción.', icon: 'error' });
                return;
            }

            $('#codigo_recepcion').val(d.codigo_recepcion);
            $('#numero_rm').val(d.numero_rm);

            /* El titulo se pone de nuevo con el NUMERO que devolvio el
               servidor. El del clic se arma con lo que lleva el enlace de la
               grilla, que segun como esten configuradas las columnas puede
               ser el codigo interno: el modal decia "Recepción 6" mientras
               el documento es RM-000006. */
            if (d.numero_rm) { $('#lbltitulo').html('Recepción ' + d.numero_rm); }

            /* La OC puede ya no estar en el combo -si se recibio completa-,
               asi que se agrega como opcion para poder mostrarla. */
            var $sel = $('#codigo_compras');
            if (!$sel.find('option[value="' + d.codigo_compras + '"]').length) {
                $sel.append($('<option>', { value: d.codigo_compras, text: d.numero_oc }));
            }
            $sel.val(String(d.codigo_compras));

            $('#proveedor_txt').val(d.nomprov || '');
            $('#fecha').val(d.fecha);
            $('#codigo_almacen').val(String(d.codigo_almacen));
            $('#numero_remito').val(d.numero_remito || '');
            $('#observacion').val(d.observacion || '');

            $('#aud_recibido_por').val(d.recibido_por || '—');
            $('#aud_fecha_alta').val(fechaHoraRec(d.fecha_alta));
            $('#aud_fecha_baja').val(fechaHoraRec(d.fecha_baja));
            $('#aud_modificado_por').val(d.anulada ? (d.modificado_por || '—') : '—');

            pintarLineasLectura(d.detalles);

            /* Solo lectura: una recepcion no se edita, se anula. */
            $('#rec_form').find('input, select').not('[name=csrf]').prop('disabled', true);
            $('#btnguardar').hide();
            $('#btnanular').toggle(!d.anulada);
            $('#aviso_anulada').toggle(!!d.anulada);
            $('[data-panel="rec_auditoria"]').show();
        })
        .fail(function (xhr) {
            console.error('[Recepcion] buscar:', xhr.status, xhr.responseText);
            Swal.fire({ title: 'Recepción', text: 'No se pudo leer la recepción.', icon: 'error' });
        });
}

$(document).on('click', '#tabla_datos .recepcion-link', function (e) {
    e.preventDefault();

    var numero = $.trim(String($(this).data('id') || $(this).text() || ''));
    if (numero === '' || numero === 'undefined') { return; }

    limpiarFormularioRecepcion();

    /* Provisorio: si lo que lleva el enlace es el codigo interno, poner
       "Recepción 6" durante medio segundo confunde. Se deja el titulo
       generico y cargarRecepcionEnModal() lo completa con el numero real
       -RM-000006- cuando contesta el servidor. */
    $('#lbltitulo').html(/^\d+$/.test(numero) ? 'Recepción' : 'Recepción ' + numero);
    $('#modalrec').modal('show');
    cargarRecepcionEnModal(numero);
});


/* =========================================================================
   ANULAR
   ========================================================================= */
$(document).on('click', '#btnanular', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_recepcion').val() || ''));
    if (codigo === '') { return; }

    /* El cartel dice las DOS consecuencias. Antes nombraba solo la orden,
       y la que importa de verdad es la del stock: la mercadería sale del
       depósito. El de Ingreso sin OC ya lo decía; este no, y era la misma
       operación contada a medias. */
    swalEnModalRec({
        title: 'Anular la recepción',
        html: 'La mercadería <b>vuelve a salir del depósito</b>, al mismo lote y al mismo costo, ' +
              'y la orden vuelve a quedar con esas cantidades pendientes.<br>' +
              '<small>Si algo de eso ya se vendió o se usó, la base no va a dejar anularla. ' +
              'No se puede deshacer.</small>',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, anular',
        cancelButtonText: 'No'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({
            url: URL_REC + '?op=anular',
            type: 'POST',
            data: { codigo_recepcion: codigo, csrf: $('#rec_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Recepción', text: (data && data.error) || 'No se pudo anular.', icon: 'error' });
                return;
            }
            $('#modalrec').modal('hide');
            Swal.fire({ title: 'Anulada', text: 'La recepción quedó anulada.', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = (xhr.responseJSON && xhr.responseJSON.error) || 'No se pudo anular la recepción.';
            Swal.fire({ title: 'Recepción', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   ENTRAR DESDE UNA OC APROBADA

   El boton "Generar recepción" del modal de Compras trae aca con
   ?desde_compra=<codigo interno>. Se abre el alta con esa OC ya elegida y sus
   renglones pendientes cargados. El parametro se borra de la barra de
   direcciones antes de abrir, para que un F5 no vuelva a abrir el alta.
   ========================================================================= */
$(document).ready(function () {
    var params = new URLSearchParams(window.location.search);
    var desde  = params.get('desde_compra');

    if (!desde || !/^\d+$/.test(desde)) { return; }

    try {
        params.delete('desde_compra');
        window.history.replaceState({}, '', window.location.pathname + (params.toString() ? '?' + params.toString() : ''));
    } catch (err) {
        console.error('[Recepcion] no se pudo limpiar la URL:', err);
    }

    abrirAltaRecepcion(desde);
});
