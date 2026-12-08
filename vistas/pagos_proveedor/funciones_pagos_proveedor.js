/* =========================================================================
   PAGOS A PROVEEDORES - JS del modulo

   Un pago es UNA salida de plata y por dentro se reparte entre las facturas
   que cubre.

   EL IMPORTE DEL PAGO NO SE ESCRIBE: es la suma de la columna "A pagar", y
   lo vuelve a calcular dbo.GuardarPagoProveedor en la base. Lo que se ve
   aca es un espejo. Si el importe viniera del navegador, podria no
   coincidir con lo que realmente se imputo y la deuda del proveedor
   dejaria de cuadrar con la plata que salio.

   Un pago no se edita: se anula y se hace otro. El saldo de las facturas
   vuelve solo, porque el saldo se calcula.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_pagos_proveedor.php.
   ========================================================================= */

var URL_PP = '../../controladores/pagos_proveedor.php';

var CONFIG_LISTADO_PP = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_PP + '?op=listar',
    exportTitle: 'Pagos a proveedores',
    linkColumnIndex: 1,   // la 0 es la de seleccion; la 1 es el Nº DE PAGO
    linkClass: 'pago-link',
    linkDataAttr: 'numero_pago'
};

var FORMAS_PAGO = [];
var PENDIENTES  = [];   // las facturas que se le deben al proveedor elegido
var SOLO_LECTURA = false;

function attrPp(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtPp(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numPp(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaPp(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISOPp() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

function csrfPp() { return $('#pag_form input[name=csrf]').val(); }

function swalPp(opciones) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById('modalpag');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

function avisoPp(html, clase) {
    $('#pag_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
                   .addClass(clase || 'alert-info').html(html).show();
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

    initTablaDatos(CONFIG_LISTADO_PP);

    $.getJSON(URL_PP + '?op=arranque')
    .done(function (d) { if (d && d.success) { FORMAS_PAGO = d.formas_pago || []; } })
    .fail(function (xhr) { console.error('[PagosProv] arranque:', xhr.status, xhr.responseText); });
});

function recargarListadoPp() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_PP);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalpag', recargarListadoPp);

function pintarFormasPago(seleccionada) {
    var html = '';
    FORMAS_PAGO.forEach(function (f) {
        html += '<option value="' + attrPp(f.codigo_tipo_pago) + '"' +
                (String(seleccionada) === String(f.codigo_tipo_pago) ? ' selected' : '') + '>' +
                txtPp(f.nombre_tipo_pago) + '</option>';
    });
    $('#codigo_tipo_pago').html(html || '<option value="">(no hay formas de pago cargadas)</option>');
}


/* =========================================================================
   NUEVO PAGO
   ========================================================================= */
function limpiarPago() {
    PENDIENTES = []; SOLO_LECTURA = false;

    $('#codigo_pago, #pag_numero, #pag_codprov').val('');
    $('#pag_prov_buscar, #referencia, #pag_observacion, #pag_repartir').val('');
    $('#pag_prov_elegido').text('—');
    $('#pag_prov_resultados').empty();
    $('#pag_fecha').val(hoyISOPp());
    $('#pag_aviso').hide();
    $('#pag_k_deuda, #pag_k_queda').text('—');
    $('#pag_form').find('input, select').not('[name=csrf]').prop('disabled', false);
    pintarFormasPago(null);
    pintarPendientes();
    recalcularPago();
}

$(document).on('click', '#btnnuevo', function () {
    limpiarPago();
    $('#pag_titulo').text('Nuevo pago a proveedor');
    $('#pag_btn_anular').hide();
    $('#pag_btn_guardar').show();
    $('#modalpag').modal('show');
    setTimeout(function () { $('#pag_prov_buscar').trigger('focus'); }, 300);
});


/* =========================================================================
   PROVEEDOR
   ========================================================================= */
var tProvP = null;

$(document).on('input', '#pag_prov_buscar', function () {
    var texto = $.trim($(this).val());
    clearTimeout(tProvP);
    if (texto.length < 2) { $('#pag_prov_resultados').empty(); return; }

    tProvP = setTimeout(function () {
        $.getJSON(URL_PP + '?op=proveedores', { q: texto })
        .done(function (d) {
            var $r = $('#pag_prov_resultados').empty();
            if (!d || !d.success || !d.proveedores.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                return;
            }
            d.proveedores.forEach(function (p) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small pag-prov" ' +
                    'data-id="' + attrPp(p.codprov) + '" data-nombre="' + attrPp(p.nomprov) + '" ' +
                    'data-deuda="' + attrPp(p.deuda) + '">' +
                    txtPp(p.nomprov) +
                    '<span class="text-muted">' + (p.ruc ? ' · ' + txtPp(p.ruc) : '') + '</span>' +
                    '<span class="float-end">' +
                      (Number(p.deuda) > 0 ? 'debe <b>' + numPp(p.deuda) + '</b>' :
                       '<span class="text-success">sin deuda</span>') +
                    '</span></button>');
            });
        })
        .fail(function (xhr) { console.error('[PagosProv] proveedores:', xhr.status, xhr.responseText); });
    }, 300);
});

$(document).on('click', '.pag-prov', function () {
    var id = $(this).data('id');

    $('#pag_codprov').val(id);
    $('#pag_prov_elegido').text($(this).data('nombre'));
    $('#pag_k_deuda').text(numPp($(this).data('deuda')));
    $('#pag_prov_buscar').val('');
    $('#pag_prov_resultados').empty();

    cargarPendientes(id);
});

function cargarPendientes(codprov) {
    $('#tabla_pendientes tbody').html(
        '<tr><td colspan="9" class="text-muted">Cargando…</td></tr>');

    $.getJSON(URL_PP + '?op=pendientes', { codprov: codprov })
    .done(function (d) {
        if (!d || !d.success) {
            $('#tabla_pendientes tbody').html('<tr><td colspan="9" class="text-danger">' +
                txtPp((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }

        PENDIENTES = (d.facturas || []).map(function (f) {
            f.aplicar = '';   // lo que el usuario decide pagarle a esta factura
            return f;
        });

        pintarPendientes();
        recalcularPago();

        if (!PENDIENTES.length) {
            avisoPp('Este proveedor no tiene facturas pendientes. ' +
                    'Cargá primero la factura en <b>Facturas de Proveedor</b>.', 'alert-warning');
        } else {
            $('#pag_aviso').hide();
        }
    })
    .fail(function (xhr) {
        console.error('[PagosProv] pendientes:', xhr.status, xhr.responseText);
        $('#tabla_pendientes tbody').html('<tr><td colspan="9" class="text-danger">' +
            'No se pudieron leer las facturas pendientes.</td></tr>');
    });
}


/* =========================================================================
   LA TABLA DE FACTURAS PENDIENTES
   ========================================================================= */
function pintarPendientes() {
    var $tb = $('#tabla_pendientes tbody').empty();

    if (!PENDIENTES.length) {
        $tb.append('<tr><td colspan="9" class="text-center text-muted py-4">' +
                   'Elegí un proveedor para ver lo que se le debe.</td></tr>');
        $('#pag_pie').text('Elegí un proveedor para ver lo que se le debe.');
        return;
    }

    PENDIENTES.forEach(function (f, i) {
        var vencida = Number(f.vencida) === 1;
        var dias    = f.dias_para_vencer;

        /* La situacion se dice con PALABRAS ademas del color de la fila:
           con solo color, quien no distingue rojo de blanco no se entera. */
        var situacion, clase;
        if (vencida) {
            situacion = 'VENCIDA hace ' + numPp(Math.abs(Number(dias)), 0) + ' día(s)';
            clase = 'txt-vencida';
        } else if (dias === null || dias === undefined) {
            situacion = 'sin vencimiento';
            clase = '';
        } else if (Number(dias) <= 7) {
            situacion = 'vence en ' + numPp(dias, 0) + ' día(s)';
            clase = 'txt-pronto';
        } else {
            situacion = 'vence en ' + numPp(dias, 0) + ' días';
            clase = '';
        }

        $tb.append('<tr data-i="' + i + '"' + (vencida ? ' class="fila-vencida"' : '') + '>' +
            '<td>' + txtPp(f.numero_factura) + '</td>' +
            '<td>' + fechaPp(f.fecha) + '</td>' +
            '<td>' + fechaPp(f.fecha_vencimiento) + '</td>' +
            '<td class="' + clase + '">' + txtPp(situacion) + '</td>' +
            '<td>' + txtPp(f.moneda || '—') + '</td>' +
            '<td class="text-end">' + numPp(f.total) + '</td>' +
            '<td class="text-end fw-semibold">' + numPp(f.saldo) + '</td>' +
            '<td class="text-end"><input type="number" class="form-control form-control-sm aplicar" ' +
                'min="0" step="any" value="' + attrPp(f.aplicar) + '"></td>' +
            '<td><button type="button" class="btn btn-sm btn-link p-0 todo" title="Pagar el saldo entero">' +
                'todo</button></td>' +
            '</tr>');
    });

    $('#pag_pie').html(PENDIENTES.length + ' factura(s) pendientes. ' +
        'Escribí cuánto le vas a pagar a cada una, o usá <b>Repartir desde la más vieja</b>.');
}

/* Cada tecla actualiza el modelo y los totales, pero NO repinta la tabla:
   repintarla mientras se tipea le saca el foco al campo. */
$(document).on('input', '#tabla_pendientes input.aplicar', function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !PENDIENTES[i]) { return; }

    var crudo = $.trim(String($(this).val()));
    var n = Number(crudo);

    if (crudo !== '' && (isNaN(n) || n < 0)) {
        $(this).addClass('is-invalid');
        return;
    }

    /* Mas de lo que se debe no tiene sentido: seria un anticipo, y los
       anticipos no existen en este modulo. Se avisa y se recorta al saldo. */
    if (n > Number(PENDIENTES[i].saldo)) {
        $(this).val(PENDIENTES[i].saldo);
        n = Number(PENDIENTES[i].saldo);
        avisoPp('A la factura <b>' + txtPp(PENDIENTES[i].numero_factura) + '</b> se le deben ' +
                numPp(PENDIENTES[i].saldo) + ': no se le puede aplicar más que eso.', 'alert-warning');
    }

    $(this).removeClass('is-invalid');
    PENDIENTES[i].aplicar = crudo === '' ? '' : n;

    recalcularPago();
});

$(document).on('click', '#tabla_pendientes .todo', function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !PENDIENTES[i]) { return; }

    PENDIENTES[i].aplicar = Number(PENDIENTES[i].saldo);
    $tr.find('input.aplicar').val(PENDIENTES[i].aplicar);
    recalcularPago();
});

/* Reparte un importe entre las facturas, de la mas vieja a la mas nueva.
   Es como se paga de verdad: primero lo que vence antes.

   PENDIENTES ya viene ordenado asi desde la base -por vencimiento y
   despues por fecha-, asi que alcanza con recorrerlo en orden. */
$(document).on('click', '#pag_btn_repartir', function () {
    var disponible = Number($('#pag_repartir').val());

    if (!disponible || isNaN(disponible) || disponible <= 0) {
        swalPp({ title: '¿Cuánto tenés para pagar?',
                 text: 'Escribí el importe y volvé a tocar el botón.', icon: 'info' });
        $('#pag_repartir').trigger('focus');
        return;
    }
    if (!PENDIENTES.length) { return; }

    var queda = disponible;

    PENDIENTES.forEach(function (f) {
        var saldo = Number(f.saldo);
        if (queda <= 0) { f.aplicar = ''; return; }

        var pone = Math.min(queda, saldo);
        pone = Math.round(pone * 100) / 100;
        f.aplicar = pone > 0 ? pone : '';
        queda = Math.round((queda - pone) * 100) / 100;
    });

    pintarPendientes();
    recalcularPago();

    if (queda > 0) {
        avisoPp('Se repartieron ' + numPp(disponible - queda) + ' y <b>sobran ' + numPp(queda) +
                '</b>: alcanza para pagar todo lo que se le debe.', 'alert-success');
    } else {
        avisoPp('Se repartieron los ' + numPp(disponible) + ' desde la factura más vieja.', 'alert-info');
    }
});

$(document).on('click', '#pag_btn_limpiar', function () {
    PENDIENTES.forEach(function (f) { f.aplicar = ''; });
    $('#pag_repartir').val('');
    $('#pag_aviso').hide();
    pintarPendientes();
    recalcularPago();
});


/* =========================================================================
   TOTALES

   Espejo de lo que va a calcular la base. Al servidor viajan factura e
   importe, nunca el total.
   ========================================================================= */
/* LAS MONEDAS NO SE SUMAN

   Un pago es de UNA moneda: la base lo rechaza si se mezclan. Pero la
   pantalla sumaba igual la columna "A pagar" y la deuda del proveedor sin
   mirar la moneda, asi que 60.000 guaranies mas 1.000 dolares daban "61.000"
   y el cartel de confirmacion repetia ese numero. El error recien aparecia
   despues de apretar REGISTRAR.

   Ahora la cuenta se hace por moneda: si se esta pagando en una sola, los
   totales son de esa moneda y lo dicen; si hay dos, no se muestra una suma
   que no significa nada y se avisa antes. */
function monedaDe(f) {
    return $.trim(String(f.moneda || ''));
}

function totalesPago() {
    var total = 0, facturas = 0, monedas = [];

    PENDIENTES.forEach(function (f) {
        var a = Number(f.aplicar);
        if (a > 0) {
            total += a;
            facturas++;
            var m = monedaDe(f);
            if (m !== '' && monedas.indexOf(m) === -1) { monedas.push(m); }
        }
    });

    /* La moneda del pago: la unica que se esta pagando. Si todavia no se
       aplico nada y el proveedor debe en una sola moneda, es esa. */
    var todas = [];
    PENDIENTES.forEach(function (f) {
        var m = monedaDe(f);
        if (m !== '' && todas.indexOf(m) === -1) { todas.push(m); }
    });

    var moneda = monedas.length === 1 ? monedas[0]
               : (monedas.length === 0 && todas.length === 1 ? todas[0] : '');

    /* La deuda, solo de la moneda en juego. Sumar las dos no da nada. */
    var deuda = 0, deudaConocida = false;
    if (moneda !== '') {
        deudaConocida = true;
        PENDIENTES.forEach(function (f) {
            if (monedaDe(f) === moneda) { deuda += Number(f.saldo) || 0; }
        });
    }

    return {
        total:         Math.round(total * 100) / 100,
        facturas:      facturas,
        monedas:       monedas,
        mezcla:        monedas.length > 1,
        moneda:        moneda,
        deudaConocida: deudaConocida,
        deuda:         Math.round(deuda * 100) / 100,
        queda:         Math.round((deuda - total) * 100) / 100
    };
}

function recalcularPago() {
    var t = totalesPago();
    var suf = t.moneda ? ' ' + t.moneda : '';

    $('#pag_k_total').text(t.mezcla ? '—' : numPp(t.total) + suf);
    $('#pag_k_facturas').text(numPp(t.facturas, 0));
    $('#pag_k_queda').text(PENDIENTES.length && t.deudaConocida && !t.mezcla
                           ? numPp(t.queda) + suf : '—');
    if (PENDIENTES.length) {
        $('#pag_k_deuda').text(t.deudaConocida ? numPp(t.deuda) + suf : '—');
    }

    if (t.mezcla) {
        avisoPp('Estás mezclando <b>' + txtPp(t.monedas.join(' y ')) + '</b> en un mismo pago. ' +
                'Un pago es de una sola moneda: dejá en cero las facturas de la otra y hacé ' +
                'un segundo pago para esas.', 'alert-danger');
    }
}


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#pag_btn_guardar', function () {

    var faltan = [];
    if (!$.trim($('#pag_codprov').val()))     { faltan.push('el proveedor'); }
    if (!$('#codigo_tipo_pago').val())        { faltan.push('la forma de pago'); }

    var aplicaciones = PENDIENTES
        .filter(function (f) { return Number(f.aplicar) > 0; })
        .map(function (f) {
            return { codigo_factura: f.codigo_factura, importe_aplicado: Number(f.aplicar) };
        });

    if (!aplicaciones.length) { faltan.push('cuánto pagarle a alguna factura'); }

    if (faltan.length) {
        swalPp({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var t = totalesPago();

    /* Se corta aca en vez de dejar que lo rechace la base: el mensaje es el
       mismo y llega antes de confirmar un importe que no existe. */
    if (t.mezcla) {
        swalPp({
            title: 'Dos monedas en un pago',
            html: 'Marcaste facturas en <b>' + txtPp(t.monedas.join(' y ')) + '</b>. ' +
                  'Las facturas de un mismo pago tienen que ser todas de la misma moneda.<br>' +
                  '<small>Dejá en cero las de una moneda y hacé un segundo pago para esas.</small>',
            icon: 'warning'
        });
        return;
    }

    var $b = $(this);

    swalPp({
        title: 'Registrar el pago',
        html: 'Vas a registrar un pago de <b>' + numPp(t.total) +
              (t.moneda ? ' ' + txtPp(t.moneda) : '') + '</b> repartido entre <b>' +
              t.facturas + '</b> factura(s).<br>' +
              '<small>Después de guardarlo no se edita: si está mal, se anula y se hace otro.</small>',
        icon: 'question', showCancelButton: true,
        confirmButtonText: 'Registrar', cancelButtonText: 'Volver'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $b.prop('disabled', true);

        $.ajax({
            url: URL_PP + '?op=guardar', type: 'POST', dataType: 'json',
            data: {
                csrf:             csrfPp(),
                codprov:          $('#pag_codprov').val(),
                codigo_tipo_pago: $('#codigo_tipo_pago').val(),
                fecha:            $('#pag_fecha').val(),
                referencia:       $.trim($('#referencia').val()),
                observacion:      $.trim($('#pag_observacion').val()),
                /* Al servidor van factura e importe. El total NO: lo calcula
                   GuardarPagoProveedor sumando estas lineas. */
                aplicaciones:     aplicaciones
            }
        })
        .done(function (d) {
            if (!d || !d.success) {
                swalPp({ title: 'No se pudo guardar',
                         text: (d && d.error) || 'No se pudo registrar el pago.', icon: 'error' });
                return;
            }
            swalPp({
                title: 'Pago ' + d.numero_pago,
                html: 'Importe: <b>' + numPp(d.importe) + '</b>',
                icon: 'success'
            }).then(function () { abrirPago(d.numero_pago); });
        })
        .fail(function (xhr) {
            console.error('[PagosProv] guardar:', xhr.status, xhr.responseText);
            var m = 'No se pudo registrar el pago.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalPp({ title: 'No se pudo guardar', text: m, icon: 'error' });
        })
        .always(function () { $b.prop('disabled', false); });
    });
});


/* =========================================================================
   ABRIR UN PAGO (solo lectura)
   ========================================================================= */
$(document).on('click', '#tabla_datos .pago-link', function (e) {
    e.preventDefault();
    var numero = $.trim(String($(this).data('id') || ''));
    if (!numero || numero === 'undefined') { return; }
    abrirPago(numero);
});

function abrirPago(numero) {
    $.getJSON(URL_PP + '?op=buscar', { numero_pago: numero })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Pago', text: (d && d.error) || 'No se pudo abrir.', icon: 'error' });
            return;
        }
        pintarPagoGuardado(d);
        $('#modalpag').modal('show');
    })
    .fail(function (xhr) {
        console.error('[PagosProv] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Pago', text: 'No se pudo abrir el pago.', icon: 'error' });
    });
}

function pintarPagoGuardado(d) {
    limpiarPago();
    SOLO_LECTURA = true;

    $('#codigo_pago').val(d.codigo_pago);
    $('#pag_numero').val(d.numero_pago);
    $('#pag_titulo').text('Pago ' + (d.numero_pago || '') + ' — ' + (d.nomprov || ''));

    $('#pag_codprov').val(d.codprov);
    $('#pag_prov_elegido').text((d.nomprov || '') + (d.ruc ? ' · ' + d.ruc : ''));
    $('#pag_fecha').val(d.fecha ? String(d.fecha).substr(0, 10) : '');
    $('#referencia').val(d.referencia || '');
    $('#pag_observacion').val(d.observacion || '');

    pintarFormasPago(d.codigo_tipo_pago);

    /* Un pago no se edita: todo de solo lectura, con el boton Anular. */
    $('#pag_form').find('input, select').not('[name=csrf]').prop('disabled', true);
    $('#pag_btn_guardar').hide();
    $('#pag_btn_anular').toggle(!d.anulado);

    if (d.anulado) {
        avisoPp('Este pago está <b>ANULADO</b> desde el ' + fechaPp(d.fecha_baja, true) +
                (d.anulo ? ' por ' + txtPp(d.anulo) : '') +
                (d.motivo_anulacion ? '.<br>Motivo: ' + txtPp(d.motivo_anulacion) : '.') +
                '<br>El saldo de las facturas volvió solo.', 'alert-danger');
    } else {
        avisoPp('Un pago no se edita. Si está mal, <b>anulalo</b> y hacé otro: ' +
                'al anular, el saldo de las facturas vuelve.', 'alert-info');
    }

    /* La tabla muestra lo que se imputo, no lo pendiente de hoy. */
    var $tb = $('#tabla_pendientes tbody').empty();
    (d.detalle || []).forEach(function (f) {
        $tb.append('<tr>' +
            '<td>' + txtPp(f.numero_factura) + '</td>' +
            '<td>' + fechaPp(f.fecha) + '</td>' +
            '<td>' + fechaPp(f.fecha_vencimiento) + '</td>' +
            '<td class="text-muted">imputado en este pago</td>' +
            '<td>' + txtPp(d.moneda || '—') + '</td>' +
            '<td class="text-end">' + numPp(f.total) + '</td>' +
            '<td class="text-end">' + numPp(f.saldo_actual) + '</td>' +
            '<td class="text-end fw-semibold">' + numPp(f.importe_aplicado) + '</td>' +
            '<td></td></tr>');
    });

    $('#pag_pie').html('Este pago se repartió entre ' + (d.detalle || []).length +
        ' factura(s). La columna <b>Saldo</b> es el saldo de hoy, no el del día del pago.');

    $('#pag_k_total').text(numPp(d.importe));
    $('#pag_k_facturas').text(numPp((d.detalle || []).length, 0));
    $('#pag_k_deuda').text('—');
    $('#pag_k_queda').text('—');
}


/* =========================================================================
   ANULAR
   ========================================================================= */
$(document).on('click', '#pag_btn_anular', function () {
    var cp = $.trim($('#codigo_pago').val());
    if (!cp) { return; }

    swalPp({
        title: '¿Anular el pago?',
        html: 'El saldo de las facturas que cubría vuelve a quedar pendiente.<br>' +
              '<small>No se puede deshacer. Si cargaste mal, anulá y hacé otro.</small>',
        input: 'text', inputLabel: 'Motivo (opcional)',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_PP + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfPp(), codigo_pago: cp, motivo: r.value || '' } })
        .done(function (d) {
            if (!d || !d.success) {
                swalPp({ title: 'No se pudo anular', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            swalPp({
                title: 'Pago anulado',
                html: 'Volvieron a quedar pendientes <b>' + numPp(d.liberadas, 0) + '</b> factura(s).',
                icon: 'success'
            }).then(function () { abrirPago($('#pag_numero').val()); });
        })
        .fail(function (xhr) {
            console.error('[PagosProv] anular:', xhr.status, xhr.responseText);
            var m = 'No se pudo anular el pago.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalPp({ title: 'No se pudo anular', text: m, icon: 'error' });
        });
    });
});
