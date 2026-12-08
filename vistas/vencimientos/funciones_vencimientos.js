/* =========================================================================
   VENCIMIENTOS - JS del modulo

   Lotes CON STOCK que estan por vencer o ya vencieron. Los dias de
   anticipacion salen de la configuracion 'stock_dias_aviso_vencimiento',
   la misma que usa la consulta de stock: si los dos lugares usaran
   criterios distintos, uno de los dos estaria mintiendo.

   Esta pantalla solo lee. Sacar del stock lo vencido se hace desde
   Inventarios, con un ajuste.

   Necesita jQuery, Bootstrap y SweetAlert2.
   ========================================================================= */

var URL_VC = '../../controladores/vencimientos.php';

var LOTES = [];

function txtVc(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numVc(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaVc(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})/);
    return m ? m[3] + '/' + m[2] + '/' + m[1] : String(valor);
}

$(document).ready(cargar);

$(document).on('click', '#v_ver', cargar);
$(document).on('change', '#v_almacen, #v_vencidos', cargar);

function cargar() {
    $('#tabla_venc tbody').html('<tr><td colspan="8" class="text-muted py-3">Cargando…</td></tr>');

    $.getJSON(URL_VC + '?op=listar', {
        codigo_almacen:   $('#v_almacen').val(),
        dias:             $.trim($('#v_dias').val()),
        incluir_vencidos: $('#v_vencidos').is(':checked') ? '1' : '0'
    })
    .done(function (d) {
        var $tb = $('#tabla_venc tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="8" class="text-danger py-3">' +
                       txtVc((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }

        var r = d.resumen || {};
        $('#k_lotes').text(numVc(r.lotes, 0));
        $('#k_vencidos').text(numVc(r.vencidos, 0));
        $('#k_semana').text(numVc(r.esta_semana, 0));
        $('#k_valor').text(numVc(r.valor_total));

        /* Si el usuario no escribio nada, se muestra el numero que salio de
           la configuracion: asi se entiende con que criterio esta mirando. */
        if (!$.trim($('#v_dias').val()) && r.dias_aviso) {
            $('#v_dias').attr('placeholder', r.dias_aviso + ' (configurado)');
        }

        LOTES = d.lotes || [];

        if (!LOTES.length) {
            $tb.append('<tr><td colspan="8" class="text-center text-muted py-4">' +
                       'No hay nada por vencer con esos filtros. Buena señal.</td></tr>');
            $('#v_pie').text('Sin resultados.');
            return;
        }

        LOTES.forEach(function (l) {
            var s = String(l.situacion);
            var clase = s === 'VENCIDO' ? 'fila-vencido'
                      : (s === 'VENCE HOY' || s === 'VENCE ESTA SEMANA') ? 'fila-semana' : '';
            var claseTxt = s === 'VENCIDO' ? 'txt-vencido'
                         : (s === 'VENCE HOY' || s === 'VENCE ESTA SEMANA') ? 'txt-semana' : '';

            $tb.append('<tr class="' + clase + '">' +
                '<td class="' + claseTxt + '">' + txtVc(s) + '</td>' +
                '<td>' + fechaVc(l.Fecha_vencimiento) + '</td>' +
                '<td class="text-end">' + numVc(l.dias, 0) + '</td>' +
                '<td>' + txtVc(l.nombre_producto) +
                    (l.codigo_barras ? ' <span class="text-muted">· ' + txtVc(l.codigo_barras) + '</span>' : '') +
                    '</td>' +
                '<td>' + txtVc(l.numero_lote || '—') + '</td>' +
                '<td>' + txtVc(l.nombre_almacen || '—') + '</td>' +
                '<td class="text-end">' + numVc(l.cantidad) +
                    ' <span class="text-muted">' + txtVc(l.unidad || '') + '</span></td>' +
                '<td class="text-end">' + numVc(l.valor) + '</td>' +
                '</tr>');
        });

        $('#v_pie').html(LOTES.length + ' lote(s) con stock. ' +
            'El <b>valor</b> es la cantidad por el costo promedio: es lo que se pierde si se vence.');
    })
    .fail(function (xhr) {
        console.error('[Vencimientos] listar:', xhr.status, xhr.responseText);
        $('#tabla_venc tbody').html('<tr><td colspan="8" class="text-danger py-3">' +
                                    'No se pudieron leer los vencimientos.</td></tr>');
    });
}

/* Copiar la lista al portapapeles, separada por tabulaciones: se pega
   directo en Excel. Es lo que se manda a quien tiene que ir a la gondola a
   sacar los vencidos. */
$(document).on('click', '#v_excel', function () {
    if (!LOTES.length) { return; }

    var filas = [['SITUACION','VENCE','DIAS','PRODUCTO','LOTE','DEPOSITO','CANTIDAD','VALOR'].join('\t')];

    LOTES.forEach(function (l) {
        filas.push([
            l.situacion, fechaVc(l.Fecha_vencimiento), l.dias,
            l.nombre_producto, l.numero_lote || '', l.nombre_almacen || '',
            l.cantidad, l.valor
        ].join('\t'));
    });

    var texto = filas.join('\n');

    /* El portapapeles moderno necesita https o localhost; si no esta, se
       cae al textarea de toda la vida en vez de no hacer nada. */
    if (navigator.clipboard && window.isSecureContext) {
        navigator.clipboard.writeText(texto).then(avisarCopiado, copiarAlaVieja);
    } else {
        copiarAlaVieja();
    }

    function copiarAlaVieja() {
        var $t = $('<textarea>').val(texto).css({ position: 'fixed', opacity: 0 }).appendTo('body');
        $t[0].select();
        try { document.execCommand('copy'); avisarCopiado(); }
        catch (e) { Swal.fire({ title: 'No se pudo copiar',
                                text: 'Copiá la tabla a mano.', icon: 'error' }); }
        $t.remove();
    }

    function avisarCopiado() {
        Swal.fire({ title: 'Lista copiada',
                    text: 'Pegala en Excel o en un mensaje: son ' + LOTES.length + ' lote(s).',
                    icon: 'success', timer: 2200, showConfirmButton: false });
    }
});
