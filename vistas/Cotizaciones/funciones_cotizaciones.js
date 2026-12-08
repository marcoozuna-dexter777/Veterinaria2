/* =========================================================================
   COTIZACIONES - JS
   Una sola pantalla: formulario a la izquierda, lista a la derecha. Las
   reglas (no futura, no la moneda base, una por moneda y dia) estan en
   GuardarCotizacion; aca solo se avisa antes.
   ========================================================================= */
var URL_COT = '../../controladores/cotizaciones.php';

function numCot(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return String(v || ''); }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0, maximumFractionDigits: (dec === undefined ? 4 : dec) });
}
function fechaCot(v) {
    var m = String(v || '').match(/^(\d{4})-(\d{2})-(\d{2})/);
    return m ? m[3] + '/' + m[2] + '/' + m[1] : String(v || '');
}
function txtCot(v) { return $('<div>').text(v === null || v === undefined ? '' : String(v)).html(); }
function hoyCot() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0') + '-' + String(h.getDate()).padStart(2, '0');
}

function cargarCotizaciones() {
    $.getJSON(URL_COT + '?op=listar')
    .done(function (d) {
        if (!d || !d.success) { Swal.fire('Cotizaciones', (d && d.error) || 'No se pudieron leer.', 'error'); return; }

        /* El combo: todas menos la base. Se conserva lo elegido. */
        var $sel = $('#cot_moneda'), elegido = $sel.val();
        $sel.empty().append('<option value="" disabled selected>Seleccione</option>');
        (d.monedas || []).forEach(function (m) {
            if (Number(m.es_base) === 1) { $('#cot_base').text(m.nombre_tipo_de_monedas); return; }
            $sel.append($('<option>', { value: m.codigo_tipo_de_monedas, text: m.nombre_tipo_de_monedas + ' (' + m.codigo_tipo_de_monedas + ')' }));
        });
        if (elegido) { $sel.val(elegido); }
        else {
            var usd = $sel.find('option').filter(function () { return /^USD/.test($(this).text()); }).first().val();
            if (usd) { $sel.val(usd); }
        }

        var $tb = $('#tabla_cotizaciones tbody').empty();
        if (!d.cotizaciones || !d.cotizaciones.length) {
            $tb.append('<tr><td colspan="6" class="text-muted">Todavía no hay cotizaciones.</td></tr>');
            return;
        }
        d.cotizaciones.forEach(function (c) {
            $tb.append('<tr>' +
                '<td class="text-center">' + fechaCot(c.fecha) + (Number(c.vigente) === 1 ? ' <span class="badge bg-success">vigente</span>' : '') + '</td>' +
                '<td class="text-center">' + txtCot(c.moneda) + '</td>' +
                '<td class="text-end">' + numCot(c.valor) + '</td>' +
                '<td>' + txtCot(c.observacion || '') + '</td>' +
                '<td class="text-center">' + txtCot(c.cargada_por || '—') + '</td>' +
                '<td class="text-center"><button type="button" class="btn btn-sm btn-outline-danger btn-borrar-cot" data-id="' + c.codigo_cotizacion + '">Eliminar</button></td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[Cotizaciones] listar:', xhr.status, xhr.responseText);
        Swal.fire('Cotizaciones', 'No se pudieron leer las cotizaciones.', 'error');
    });
}

$(document).ready(function () {
    $('#cot_fecha').val(hoyCot());
    cargarCotizaciones();
});

$(document).on('submit', '#cot_form', function (e) {
    e.preventDefault();
    var $b = $('#cot_guardar').prop('disabled', true);
    $.ajax({ url: URL_COT + '?op=guardar', type: 'POST', dataType: 'json', data: $(this).serialize() })
    .done(function (d) {
        if (d && d.success) {
            Swal.fire({ title: 'Cotización guardada', icon: 'success', timer: 1400, showConfirmButton: false });
            $('#cot_valor, #cot_obs').val('');
            cargarCotizaciones();
        } else {
            Swal.fire('Cotizaciones', (d && d.error) || 'No se pudo guardar.', 'error');
        }
    })
    .fail(function (xhr) {
        console.error('[Cotizaciones] guardar:', xhr.status, xhr.responseText);
        Swal.fire('Cotizaciones', 'No se pudo guardar la cotización.', 'error');
    })
    .always(function () { $b.prop('disabled', false); });
});

$(document).on('click', '.btn-borrar-cot', function () {
    var id = $(this).data('id');
    Swal.fire({ title: '¿Eliminar esta cotización?', text: 'Los movimientos que ya la usaron no cambian: guardaron su propio tipo de cambio.',
                icon: 'warning', showCancelButton: true, confirmButtonText: 'Eliminar', cancelButtonText: 'Cancelar' })
    .then(function (r) {
        if (!r.isConfirmed) { return; }
        $.ajax({ url: URL_COT + '?op=eliminar', type: 'POST', dataType: 'json',
                 data: { codigo_cotizacion: id, csrf: $('#cot_form input[name=csrf]').val() } })
        .done(function (d) {
            if (d && d.success) { cargarCotizaciones(); }
            else { Swal.fire('Cotizaciones', (d && d.error) || 'No se pudo eliminar.', 'error'); }
        })
        .fail(function () { Swal.fire('Cotizaciones', 'No se pudo eliminar.', 'error'); });
    });
});
