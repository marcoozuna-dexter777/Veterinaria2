/* =========================================================================
   VENTAS REGISTRADAS - JS del listado

   Esta pantalla SOLO CONSULTA. Cargar una venta se hace en el punto de
   venta (vistas/ventas/index.php, funciones_pos.js).

   Una venta no se edita: abrirla la muestra entera, de solo lectura, con el
   boton Anular. Al anular, el stock vuelve al deposito.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_ventas.php.
   ========================================================================= */

var URL_VEN = '../../controladores/ventas.php';

var CONFIG_LISTADO_VENTAS = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_VEN + '?op=listar',
    exportTitle: 'Ventas',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion; la 1 es el NUMERO
    linkClass: 'venta-link',
    linkDataAttr: 'numero_venta'
};

function txtVen(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

/* Guaranies: sin decimales. El resto, con hasta dos. */
function gs(v) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0, maximumFractionDigits: 0 });
}
function num(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaVen(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISO() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

function csrfVen() { return $('#ven_csrf').val(); }

/* SweetAlert colgado DENTRO del modal: el atrapa-foco de Bootstrap le roba
   el foco a todo lo que este fuera. */
function swalEnModalVen(opciones) {
    var modal = document.getElementById('modalven');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return Swal.fire(conf);
}


/* =========================================================================
   LISTADO
   ========================================================================= */
$(document).ready(function () {

    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar. Volve a intentar; si sigue igual, avisale al administrador.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO_VENTAS);
});

function recargarListadoVentas() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_VENTAS);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalven', recargarListadoVentas);


/* =========================================================================
   ABRIR UNA VENTA
   ========================================================================= */
$(document).on('click', '#tabla_datos .venta-link', function (e) {
    e.preventDefault();
    var numero = $.trim(String($(this).data('id') || ''));
    if (!numero || numero === 'undefined') { return; }
    abrirVenta(numero);
});

function abrirVenta(numero) {
    $.ajax({ url: URL_VEN + '?op=buscar', type: 'POST', dataType: 'json',
             data: { numero_venta: numero } })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Venta', text: (d && d.error) || 'No se pudo abrir la venta.', icon: 'error' });
            return;
        }
        pintarVenta(d);
        $('#modalven').modal('show');
    })
    .fail(function (xhr) {
        console.error('[Ventas] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Venta', text: 'No se pudo abrir la venta.', icon: 'error' });
    });
}

function pintarVenta(d) {

    $('#codigo_venta').val(d.codigo_venta);
    $('#ven_numero').val(d.numero_venta);
    $('#ven_titulo').text('Venta ' + (d.numero_venta || ''));

    $('#ven_d_almacen').text(d.nombre_almacen || '—');
    $('#ven_d_cliente').text((d.nomclie || '—') + (d.documento ? ' · ' + d.documento : ''));
    $('#ven_d_mascota').text(d.nommasc || '—');
    $('#ven_d_fecha').text(fechaVen(d.fecha, true));
    $('#ven_d_obs').text(d.observacion || '—');

    $('#ven_btn_anular').toggle(!d.anulada);

    $('#ven_aviso').removeClass('alert-danger alert-info').show();
    if (d.anulada) {
        $('#ven_aviso').addClass('alert-danger').html(
            'Esta venta está <b>ANULADA</b> desde el ' + fechaVen(d.fecha_baja, true) +
            (d.anulo ? ' por ' + txtVen(d.anulo) : '') +
            (d.motivo_anulacion ? '.<br>Motivo: ' + txtVen(d.motivo_anulacion) : '.') +
            '<br>El stock volvió al depósito.');
    } else {
        $('#ven_aviso').addClass('alert-info').html(
            'Una venta no se edita. Si está mal, <b>anulala</b> y hacé otra: al anular, el stock vuelve.' +
            (d.nombre_lista ? '<br>Se vendió con la lista <b>' + txtVen(d.nombre_lista) + '</b>.' : ''));
    }

    /* ---- detalle ---- */
    var $tb = $('#tabla_lineas tbody').empty();
    var items = 0;

    (d.detalle || []).forEach(function (l) {
        var totalLinea = Number(l.cantidad) * Number(l.precio_unitario) - Number(l.descuento || 0);
        var pct = Number(l.porcentaje_impuesto) || 0;
        var iva = pct > 0 ? totalLinea * pct / (100 + pct) : 0;
        items += Number(l.cantidad);

        $tb.append('<tr>' +
            '<td>' + txtVen(l.nombre_producto) +
              (Number(l.gestiona_stock) === 0 ? ' <span class="badge bg-info">servicio</span>' : '') + '</td>' +
            '<td>' + txtVen(l.unidad || '—') + '</td>' +
            '<td class="text-end">' + num(l.cantidad) + '</td>' +
            '<td class="text-end">' + gs(l.precio_unitario) + '</td>' +
            '<td class="text-end">' + gs(l.descuento || 0) + '</td>' +
            '<td class="text-end">' + num(pct, 0) + '% <span class="text-muted">' + gs(iva) + '</span></td>' +
            '<td class="text-end fw-semibold">' + gs(totalLinea) + '</td>' +
            '</tr>');
    });

    if (!(d.detalle || []).length) {
        $tb.append('<tr><td colspan="7" class="text-muted">La venta no tiene líneas.</td></tr>');
    }

    /* ---- pagos ---- */
    var $tp = $('#tabla_pagos tbody').empty();
    (d.pagos || []).forEach(function (p) {
        $tp.append('<tr><td>' + txtVen(p.nombre_tipo_cobro) + '</td>' +
                   '<td class="text-end">' + gs(p.importe) + '</td>' +
                   '<td>' + txtVen(p.referencia || '—') + '</td></tr>');
    });

    /* Los totales GUARDADOS, no recalculados: es lo que se cobro. */
    $('#ven_k_total').text(gs(d.total));
    $('#ven_k_iva').text(gs(d.total_iva));
    $('#ven_k_exento').text(gs(d.total_exento));
    $('#ven_k_desc').text(gs(d.total_descuento));
    $('#ven_k_items').text(num(items));

    /* ---- desglose de IVA y auditoria ---- */
    var $ti = $('#tabla_iva tbody').empty();
    (d.iva || []).forEach(function (x) {
        $ti.append('<tr>' +
            '<td>' + (Number(x.porcentaje_impuesto) === 0 ? 'Exenta' : num(x.porcentaje_impuesto, 0) + '%') + '</td>' +
            '<td class="text-end">' + gs(x.gravado) + '</td>' +
            '<td class="text-end">' + gs(x.iva) + '</td>' +
            '<td class="text-end">' + gs(x.total_con_iva) + '</td>' +
            '</tr>');
    });

    $('#ven_k_vendio').text(d.vendio || '—');
    $('#ven_k_alta').text(fechaVen(d.fecha_alta, true));
}


/* =========================================================================
   ANULAR
   ========================================================================= */
$(document).on('click', '#ven_btn_anular', function () {
    var codigo = $.trim($('#codigo_venta').val());
    if (!codigo) { return; }

    swalEnModalVen({
        title: '¿Anular la venta?',
        html: 'El stock vuelve al depósito y la venta deja de contar para la caja.<br>' +
              '<small>No se puede deshacer. Si cargaste mal, anulá y hacé otra.</small>',
        input: 'text',
        inputLabel: 'Motivo (opcional)',
        inputPlaceholder: 'Por ejemplo: se cargó el producto equivocado',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_VEN + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfVen(), codigo_venta: codigo, motivo: r.value || '' } })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalVen({ title: 'No se pudo anular', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            swalEnModalVen({
                title: 'Venta anulada',
                html: 'Se devolvieron <b>' + d.devueltos + '</b> movimiento(s) de stock al depósito.',
                icon: 'success'
            }).then(function () { abrirVenta($('#ven_numero').val()); });
        })
        .fail(function (xhr) {
            console.error('[Ventas] anular:', xhr.status, xhr.responseText);
            var m = 'No se pudo anular la venta.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalEnModalVen({ title: 'No se pudo anular', text: m, icon: 'error' });
        });
    });
});


/* =========================================================================
   CIERRE DE CAJA
   ========================================================================= */
$(document).on('click', '#btncaja', function () {
    if (!$('#caja_desde').val()) { $('#caja_desde').val(hoyISO()); }
    if (!$('#caja_hasta').val()) { $('#caja_hasta').val(hoyISO()); }
    $('#modalcaja').modal('show');
    cargarCaja();
});

$(document).on('click', '#caja_ver', cargarCaja);

function cargarCaja() {
    var $tb = $('#tabla_caja tbody').html('<tr><td colspan="3" class="text-muted">Cargando…</td></tr>');

    $.getJSON(URL_VEN + '?op=caja', {
        desde: $('#caja_desde').val(),
        hasta: $('#caja_hasta').val(),
        solo_mio: $('#caja_solo_mio').is(':checked') ? '1' : '0'
    })
    .done(function (d) {
        $tb.empty();
        if (!d || !d.success) {
            $tb.append('<tr><td colspan="3" class="text-danger">' +
                       txtVen((d && d.error) || 'No se pudo armar el cierre.') + '</td></tr>');
            return;
        }
        if (!d.filas.length) {
            $tb.append('<tr><td colspan="3" class="text-muted">No hay ventas cobradas en ese rango.</td></tr>');
            $('#caja_t_ventas').text('0');
            $('#caja_t_importe').text('0');
            return;
        }
        var ti = 0;
        d.filas.forEach(function (f) {
            ti += Number(f.importe);
            $tb.append('<tr><td>' + txtVen(f.nombre_tipo_cobro) + '</td>' +
                       '<td class="text-end">' + num(f.ventas, 0) + '</td>' +
                       '<td class="text-end">' + gs(f.importe) + '</td></tr>');
        });
        /* Las ventas se cuentan por forma de cobro, asi que una venta con
           dos formas suma en las dos filas: el total de VENTAS no es la
           suma de la columna. Se aclara para que nadie lo lea mal. */
        $('#caja_t_ventas').html('<span class="text-muted" title="Una venta con dos formas de cobro aparece en las dos filas">—</span>');
        $('#caja_t_importe').text(gs(ti));
    })
    .fail(function (xhr) {
        console.error('[Ventas] caja:', xhr.status, xhr.responseText);
        $tb.html('<tr><td colspan="3" class="text-danger">No se pudo armar el cierre de caja.</td></tr>');
    });
}
