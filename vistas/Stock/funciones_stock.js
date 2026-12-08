/* =========================================================================
   STOCK - JS del modulo (solo lectura)

   La grilla sale de la vista vw_stock_actual por dbo.campos. El enlace va
   sobre el CODIGO DEL PRODUCTO -la primera columna de datos-, igual que en
   el resto de los modulos. Al tocarlo se abre el kardex del producto.
   ========================================================================= */

var URL_STK = '../../controladores/stock.php';

var CONFIG_LISTADO_STOCK = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_STK + '?op=listar',
    exportTitle: 'Stock',
    /* 0 = seleccion, 1 = codigo del producto. Se usa el default de
       initTablaDatos -el enlace sobre la primera columna de datos- para no
       quedar atados a un numero de columna fijo: el orden de las columnas
       sale de dbo.campos y puede cambiar desde ahi. */
    linkColumnIndex: 1,
    idColumnIndex: 1,
    linkClass: 'stock-link',
    linkDataAttr: 'codigo_producto'
};

/* 1234567.5 -> "1.234.567,5" (formato local, sin decimales de mas). */
function numStk(v, dec) {
    if (v === null || v === undefined || v === '') { return '—'; }
    var n = Number(v);
    if (isNaN(n)) { return String(v); }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0, maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaStk(valor, conHora) {
    if (!valor) { return ''; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

/* Texto seguro dentro de una celda. */
function txtStk(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

var TIPOS_STK = {
    STOCK_INICIAL: 'Stock inicial', RECEPCION: 'Recepción', ANULA_RECEPCION: 'Anula recepción',
    AJUSTE_ENTRADA: 'Ajuste (+)', AJUSTE_SALIDA: 'Ajuste (−)',
    TRANSF_ENTRADA: 'Transferencia (entra)', TRANSF_SALIDA: 'Transferencia (sale)',
    CONSUMO: 'Consumo', ANULA_CONSUMO: 'Anula consumo', VENTA: 'Venta', ANULA_VENTA: 'Anula venta'
};


/* =========================================================================
   LISTADO
   ========================================================================= */
$(document).ready(function () {
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({ title: 'No se pudo cargar el listado',
                    text: 'El servidor devolvio una respuesta que no se pudo interpretar. Volve a intentar; si sigue igual, avisale al administrador.',
                    icon: 'error' });
    };
    initTablaDatos(CONFIG_LISTADO_STOCK);
});


/* =========================================================================
   KARDEX
   ========================================================================= */
function cargarKardex() {
    var p = $('#stk_producto').val();
    if (!p) { return; }

    $('#stk_kardex tbody').html('<tr><td colspan="12" class="text-muted">Cargando…</td></tr>');

    $.ajax({
        url: URL_STK + '?op=kardex',
        type: 'POST',
        dataType: 'json',
        data: {
            codigo_producto: p,
            codigo_almacen: $('#stk_almacen').val(),
            desde: $('#stk_desde').val(),
            hasta: $('#stk_hasta').val()
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            Swal.fire({ title: 'Kardex', text: (d && d.error) || 'No se pudo leer el kardex.', icon: 'error', target: document.getElementById('modalstock') });
            return;
        }
        pintarCabeceraStock(d);
        pintarKardex(d.movimientos, d.saldo_inicial);
    })
    .fail(function (xhr) {
        console.error('[Stock] kardex:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Kardex', text: 'No se pudo leer el kardex.', icon: 'error', target: document.getElementById('modalstock') });
    });
}

function pintarCabeceraStock(d) {
    var p = d.producto;
    $('#stk_titulo').text('Kardex — ' + p.nombre);
    $('#stk_total').text(numStk(p.stock_total));
    $('#stk_moneda').text(p.moneda_base || 'moneda base');
    $('#stk_promedio').text(numStk(p.costo_promedio));
    $('#stk_valor').text(numStk(Number(p.stock_total || 0) * Number(p.costo_promedio || 0), 0));
    $('#stk_limites').text(numStk(p.stock_minimo) + ' / ' + numStk(p.punto_reorden) + ' / ' + numStk(p.stock_maximo));

    var otros = (d.promedios || []).filter(function (x) { return x.moneda !== p.moneda_base; });
    if (otros.length) {
        $('#stk_promedios_moneda').show().text('Promedio en otras monedas: ' +
            otros.map(function (x) { return x.moneda + ' ' + numStk(x.costo_promedio, 4); }).join(' · '));
    } else {
        $('#stk_promedios_moneda').hide();
    }

    var $tb = $('#stk_ubicaciones tbody').empty();
    if (!d.ubicaciones || !d.ubicaciones.length) {
        $tb.append('<tr><td colspan="6" class="text-muted">Sin stock en ningún depósito.</td></tr>');
    }
    (d.ubicaciones || []).forEach(function (u) {
        var clase = 'sit-' + String(u.situacion || '').replace(/ /g, '-');
        $tb.append('<tr>' +
            '<td>' + txtStk(u.deposito) + '</td>' +
            '<td>' + txtStk(u.lote || '—') + '</td>' +
            '<td>' + fechaStk(u.vencimiento) + '</td>' +
            '<td class="text-end">' + numStk(u.cantidad) + '</td>' +
            '<td class="text-end">' + numStk(u.valor, 0) + '</td>' +
            '<td><span class="badge ' + clase + '">' + txtStk(u.situacion) + '</span></td>' +
            '</tr>');
    });
}

function pintarKardex(movs, saldoInicial) {
    var $tb = $('#stk_kardex tbody').empty();

    if (Number(saldoInicial)) {
        $tb.append('<tr class="table-light"><td colspan="7"><i>Saldo anterior</i></td>' +
                   '<td class="text-end fw-semibold">' + numStk(saldoInicial) + '</td><td colspan="4"></td></tr>');
    }
    if (!movs || !movs.length) {
        $tb.append('<tr><td colspan="12" class="text-muted">Sin movimientos para ese filtro.</td></tr>');
        return;
    }

    movs.forEach(function (m) {
        var origen = '';
        if (m.moneda_origen && m.costo_unitario_origen !== null) {
            origen = m.moneda_origen + ' ' + numStk(m.costo_unitario_origen) +
                     (m.tipo_cambio && Number(m.tipo_cambio) !== 1 ? ' × ' + numStk(m.tipo_cambio, 4) : '');
        }
        $tb.append('<tr title="' + txtStk(m.observacion || '') + '">' +
            '<td>' + fechaStk(m.fecha, true) + '</td>' +
            '<td>' + txtStk(TIPOS_STK[m.tipo] || m.tipo) + '</td>' +
            '<td>' + txtStk(m.numero_documento || '') + '</td>' +
            '<td>' + txtStk(m.deposito) + '</td>' +
            '<td>' + txtStk(m.lote || '') + '</td>' +
            '<td class="text-end entrada">' + (m.entrada !== null ? numStk(m.entrada) : '') + '</td>' +
            '<td class="text-end salida">'  + (m.salida  !== null ? numStk(m.salida)  : '') + '</td>' +
            '<td class="text-end fw-semibold">' + numStk(m.saldo) + '</td>' +
            '<td class="text-end">' + numStk(m.costo_unitario) + '</td>' +
            '<td>' + txtStk(origen) + '</td>' +
            '<td class="text-end">' + numStk(m.costo_promedio_resultante) + '</td>' +
            '<td>' + txtStk(m.usuario || '') + '</td>' +
            '</tr>');
    });
}

$(document).on('click', '#tabla_datos .stock-link', function (e) {
    e.preventDefault();
    var codigo = $.trim(String($(this).data('id') || ''));
    if (!codigo || codigo === 'undefined') { return; }

    $('#stk_producto').val(codigo);
    $('#stk_almacen').val('');
    $('#stk_desde, #stk_hasta').val('');
    $('#stk_titulo').text('Kardex');
    $('#stk_ubicaciones tbody, #stk_kardex tbody').empty();
    $('#modalstock').modal('show');
    cargarKardex();
});

$(document).on('click', '#stk_filtrar', cargarKardex);
$(document).on('change', '#stk_almacen', cargarKardex);
