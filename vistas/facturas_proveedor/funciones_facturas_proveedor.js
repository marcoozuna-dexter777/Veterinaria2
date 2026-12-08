/* =========================================================================
   FACTURAS DE PROVEEDOR - JS del modulo

   La deuda con el proveedor. El numero de factura es el DEL PROVEEDOR, el
   que esta impreso en el papel: no lo genera el sistema.

   El SALDO no lo calcula esta pantalla: lo trae la base
   (dbo.SaldoFacturaProveedor). Calcularlo aca seria una segunda version de
   la misma cuenta, que tarde o temprano dice otra cosa.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_facturas_proveedor.php.
   ========================================================================= */

var URL_FP = '../../controladores/facturas_proveedor.php';

var CONFIG_LISTADO_FP = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_FP + '?op=listar',
    exportTitle: 'Facturas de proveedor',
    linkColumnIndex: 1,   // la 0 es la de seleccion; la 1 es el Nº DE FACTURA
    linkClass: 'factura-link',
    linkDataAttr: 'codigo_factura',
    /* El codigo va escondido al final de la grilla: el enlace se pinta
       sobre el numero de factura, pero lo que se manda al servidor es el
       codigo. */
    idColumnIndex: 8
};

var MONEDAS     = [];
var RECEPCIONES = [];   // las que cubre la factura que se esta editando
var CANDIDATAS  = [];   // las que ofrece el modal de "traer"
var ORDENES     = [];   // las ordenes de compra que cubre
var CAND_OC     = [];   // las que ofrece el modal de "traer de una OC"
var SOLO_LECTURA = false;

function attrFp(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtFp(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numFp(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaFp(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISOFp() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

function csrfFp() { return $('#fac_form input[name=csrf]').val(); }

/* SweetAlert colgado DENTRO del modal que este abierto: el atrapa-foco de
   Bootstrap le roba el foco a todo lo que quede fuera. */
function swalFp(opciones, idModal) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById(idModal || 'modalfac');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

function avisoFp(html, clase) {
    $('#fac_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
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

    initTablaDatos(CONFIG_LISTADO_FP);

    $.getJSON(URL_FP + '?op=arranque')
    .done(function (d) { if (d && d.success) { MONEDAS = d.monedas || []; } })
    .fail(function (xhr) { console.error('[FacturasProv] arranque:', xhr.status, xhr.responseText); });
});

function recargarListadoFp() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_FP);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalfac', recargarListadoFp);

function pintarMonedas(seleccionada) {
    var html = '';
    MONEDAS.forEach(function (m) {
        var sel = (seleccionada !== undefined && seleccionada !== null && seleccionada !== '')
            ? String(m.codigo_tipo_de_monedas) === String(seleccionada)
            : Number(m.es_base) === 1;
        html += '<option value="' + attrFp(m.codigo_tipo_de_monedas) + '"' + (sel ? ' selected' : '') + '>' +
                txtFp(m.nombre_tipo_de_monedas) + (Number(m.es_base) === 1 ? ' (base)' : '') + '</option>';
    });
    $('#codigo_moneda').html(html || '<option value="">(no hay monedas)</option>');
}


/* =========================================================================
   NUEVA FACTURA
   ========================================================================= */
function limpiarFactura() {
    RECEPCIONES = []; CANDIDATAS = []; ORDENES = []; CAND_OC = []; SOLO_LECTURA = false;

    $('#codigo_factura, #codprov').val('');
    $('#fac_prov_buscar, #numero_factura, #timbrado, #fac_observacion').val('');
    $('#fac_prov_elegido').text('—');
    $('#fac_prov_resultados').empty();
    $('#fac_fecha').val(hoyISOFp());
    $('#fecha_vencimiento').val('');
    $('#fac_total, #total_iva, #total_exento').val('');
    $('#gravado_10, #iva_10, #gravado_5, #iva_5').val('');
    $('#fac_desglose_aviso').hide().removeClass('alert-success alert-warning alert-danger');
    $('#fac_k_saldo').text('—');
    $('#fac_aviso').hide();
    $('#fac_bloque_pagos').hide();
    $('#fac_form').find('input, select').not('[name=csrf]').prop('disabled', false);
    pintarMonedas(null);
    pintarRecepciones();
    pintarOrdenes();
}

$(document).on('click', '#btnnuevo', function () {

    /* Si el arranque todavia no volvio -o fallo-, el combo de monedas
       quedaria vacio y la factura se guardaria sin moneda. Se pide de
       nuevo antes de abrir. */
    if (!MONEDAS.length) {
        $.getJSON(URL_FP + '?op=arranque').done(function (d) {
            if (d && d.success) { MONEDAS = d.monedas || []; pintarMonedas(null); }
        });
    }

    limpiarFactura();
    $('#fac_titulo').text('Nueva factura de proveedor');
    $('#fac_btn_anular').hide();
    $('#fac_btn_guardar').show();
    $('#modalfac').modal('show');
    setTimeout(function () { $('#fac_prov_buscar').trigger('focus'); }, 300);
});


/* =========================================================================
   PROVEEDOR
   ========================================================================= */
var tProv = null;

$(document).on('input', '#fac_prov_buscar', function () {
    var texto = $.trim($(this).val());
    clearTimeout(tProv);
    if (texto.length < 2) { $('#fac_prov_resultados').empty(); return; }

    /* Se espera a que deje de tipear: sin esto sale una consulta por tecla. */
    tProv = setTimeout(function () {
        $.getJSON(URL_FP + '?op=proveedores', { q: texto })
        .done(function (d) {
            var $r = $('#fac_prov_resultados').empty();
            if (!d || !d.success || !d.proveedores.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados. ' +
                          'Cargalo primero en Proveedores.</div>');
                return;
            }
            d.proveedores.forEach(function (p) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small fac-prov" ' +
                    'data-id="' + attrFp(p.codprov) + '" data-nombre="' + attrFp(p.nomprov) + '">' +
                    txtFp(p.nomprov) +
                    '<span class="text-muted">' +
                      (p.ruc ? ' · ' + txtFp(p.ruc) : '') +
                      (Number(p.deuda) > 0 ? ' · debe ' + numFp(p.deuda) : '') +
                    '</span></button>');
            });
        })
        .fail(function (xhr) { console.error('[FacturasProv] proveedores:', xhr.status, xhr.responseText); });
    }, 300);
});

$(document).on('click', '.fac-prov', function () {
    var id = $(this).data('id'), nombre = $(this).data('nombre');

    /* Cambiar de proveedor deja colgadas las recepciones del anterior: son
       de otra empresa y el procedimiento las va a rechazar igual. */
    if ($.trim(String($('#codprov').val())) !== String(id) && (RECEPCIONES.length || ORDENES.length)) {
        RECEPCIONES = []; ORDENES = [];
        pintarRecepciones();
        pintarOrdenes();
        avisoFp('Cambiaste de proveedor, así que se quitó lo que había enganchado: ' +
                'las recepciones y las órdenes eran de la otra empresa.', 'alert-warning');
    }

    $('#codprov').val(id);
    $('#fac_prov_elegido').text(nombre);
    $('#fac_prov_buscar').val('');
    $('#fac_prov_resultados').empty();
});


/* =========================================================================
   RECEPCIONES QUE CUBRE
   ========================================================================= */
function pintarRecepciones() {
    var $tb = $('#tabla_fac_rec tbody').empty();

    if (!RECEPCIONES.length) {
        $tb.append('<tr><td colspan="6" class="text-muted">Ninguna. Es opcional.</td></tr>');
        $('#fac_pie_rec').text('Opcional. Sirve para rastrear qué entrega cubre esta factura ' +
                               'y para saber qué falta facturar.');
        return;
    }

    var suma = 0;
    RECEPCIONES.forEach(function (r, i) {
        suma += Number(r.valor) || 0;
        $tb.append('<tr data-i="' + i + '">' +
            '<td>' + txtFp(r.numero_rm || r.codigo_recepcion) + '</td>' +
            '<td>' + fechaFp(r.fecha) + '</td>' +
            '<td>' + txtFp(r.numero_remito || '—') + '</td>' +
            '<td>' + txtFp(r.numero_oc || '—') + '</td>' +
            '<td class="text-end">' + numFp(r.valor) + '</td>' +
            '<td>' + (SOLO_LECTURA ? '' :
                '<button type="button" class="btn btn-sm btn-link text-danger p-0 quitar-rec">quitar</button>') +
            '</td></tr>');
    });

    $('#fac_pie_rec').html(RECEPCIONES.length + ' recepción(es), por un valor recibido de <b>' +
        numFp(suma) + '</b>. El total de la factura puede ser distinto: manda el papel.');
}

$(document).on('click', '#tabla_fac_rec .quitar-rec', function () {
    var i = Number($(this).closest('tr').data('i'));
    if (isNaN(i)) { return; }
    RECEPCIONES.splice(i, 1);
    pintarRecepciones();
});

$(document).on('click', '#fac_btn_traer', function () {
    var codprov = $.trim(String($('#codprov').val()));
    if (!codprov) {
        swalFp({ title: 'Elegí primero el proveedor',
                 text: 'Las recepciones se listan por proveedor.', icon: 'warning' });
        return;
    }

    $('#tabla_traer tbody').html('<tr><td colspan="7" class="text-muted">Cargando…</td></tr>');
    $('#modaltraer').modal('show');

    $.getJSON(URL_FP + '?op=recepciones', { codprov: codprov })
    .done(function (d) {
        var $tb = $('#tabla_traer tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="7" class="text-danger">' +
                       txtFp((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }

        /* Las que ya estan en esta factura no se vuelven a ofrecer. */
        var puestas = RECEPCIONES.map(function (r) { return String(r.codigo_recepcion); });
        CANDIDATAS = (d.recepciones || []).filter(function (r) {
            return puestas.indexOf(String(r.codigo_recepcion)) === -1;
        });

        if (!CANDIDATAS.length) {
            $tb.append('<tr><td colspan="7" class="text-muted">' +
                       'Este proveedor no tiene recepciones sin facturar.</td></tr>');
            return;
        }

        CANDIDATAS.forEach(function (r, i) {
            $tb.append('<tr>' +
                '<td><input type="checkbox" class="traer-check" data-i="' + i + '"></td>' +
                '<td>' + txtFp(r.numero_rm || r.codigo_recepcion) + '</td>' +
                '<td>' + fechaFp(r.fecha) + '</td>' +
                '<td>' + txtFp(r.numero_remito || '—') + '</td>' +
                '<td>' + txtFp(r.numero_oc || '—') + '</td>' +
                '<td class="text-end">' + numFp(r.valor) + '</td>' +
                '<td class="text-end">' + numFp(r.dias_sin_facturar, 0) + '</td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] recepciones:', xhr.status, xhr.responseText);
        $('#tabla_traer tbody').html('<tr><td colspan="7" class="text-danger">' +
                                     'No se pudieron leer las recepciones.</td></tr>');
    });
});

$(document).on('click', '#traer_btn', function () {
    var suma = 0, agregadas = 0;

    $('#tabla_traer .traer-check:checked').each(function () {
        var i = Number($(this).data('i'));
        if (isNaN(i) || !CANDIDATAS[i]) { return; }
        RECEPCIONES.push(CANDIDATAS[i]);
        suma += Number(CANDIDATAS[i].valor) || 0;
        agregadas++;
    });

    if (!agregadas) {
        swalFp({ title: 'No marcaste ninguna', icon: 'info' }, 'modaltraer');
        return;
    }

    $('#modaltraer').modal('hide');
    pintarRecepciones();
    proponerTotal();
});


/* =========================================================================
   ORDENES DE COMPRA QUE CUBRE

   La OC NO es obligatoria: hay compras que no pasan por una orden. Cuando
   la hay, sirve para proponer el total y para rastrear.
   ========================================================================= */
function pintarOrdenes() {
    var $tb = $('#tabla_fac_oc tbody').empty();

    if (!ORDENES.length) {
        $tb.append('<tr><td colspan="5" class="text-muted">' +
                   'Ninguna. Si la compra no pasó por una orden, está bien así.</td></tr>');
        $('#fac_pie_oc').text('Opcional. Si la compra no pasó por una orden, dejalo vacío.');
        return;
    }

    var suma = 0;
    ORDENES.forEach(function (o, i) {
        suma += Number(o.total) || 0;
        $tb.append('<tr data-i="' + i + '">' +
            '<td>' + txtFp(o.numero_oc || o.codigo_compras) + '</td>' +
            '<td>' + fechaFp(o.fecha) + '</td>' +
            '<td>' + txtFp(o.estado_recepcion || 'sin recibir') + '</td>' +
            '<td class="text-end">' + numFp(o.total) + '</td>' +
            '<td>' + (SOLO_LECTURA ? '' :
                '<button type="button" class="btn btn-sm btn-link text-danger p-0 quitar-oc">quitar</button>') +
            '</td></tr>');
    });

    $('#fac_pie_oc').html(ORDENES.length + ' orden(es), por un total de <b>' + numFp(suma) +
        '</b>. El total de la factura puede ser distinto: manda el papel.');
}

$(document).on('click', '#tabla_fac_oc .quitar-oc', function () {
    var i = Number($(this).closest('tr').data('i'));
    if (isNaN(i)) { return; }
    ORDENES.splice(i, 1);
    pintarOrdenes();
});

$(document).on('click', '#fac_btn_traer_oc', function () {
    var codprov = $.trim(String($('#codprov').val()));
    if (!codprov) {
        swalFp({ title: 'Elegí primero el proveedor',
                 text: 'Las órdenes de compra se listan por proveedor.', icon: 'warning' });
        return;
    }

    $('#tabla_traer_oc tbody').html('<tr><td colspan="7" class="text-muted">Cargando…</td></tr>');
    $('#modaltraeroc').modal('show');

    $.getJSON(URL_FP + '?op=compras', { codprov: codprov })
    .done(function (d) {
        var $tb = $('#tabla_traer_oc tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="7" class="text-danger">' +
                       txtFp((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }

        /* Las que ya estan en esta factura no se vuelven a ofrecer. */
        var puestas = ORDENES.map(function (o) { return String(o.codigo_compras); });
        CAND_OC = (d.compras || []).filter(function (o) {
            return puestas.indexOf(String(o.codigo_compras)) === -1;
        });

        if (!CAND_OC.length) {
            $tb.append('<tr><td colspan="7" class="text-muted">' +
                       'Este proveedor no tiene órdenes de compra sin facturar.</td></tr>');
            return;
        }

        CAND_OC.forEach(function (o, i) {
            /* Recibido menor que el total: la factura estaria adelantando
               mercaderia que todavia no llego. No se prohibe -pasa, y es
               legitimo- pero se marca. */
            var parcial = Number(o.recibido) < Number(o.total);
            $tb.append('<tr' + (parcial ? ' class="fila-vencida"' : '') + '>' +
                '<td><input type="checkbox" class="traer-oc-check" data-i="' + i + '"></td>' +
                '<td>' + txtFp(o.numero_oc || o.codigo_compras) + '</td>' +
                '<td>' + fechaFp(o.fecha) + '</td>' +
                '<td>' + txtFp(o.estado_recepcion || 'sin recibir') + '</td>' +
                '<td class="text-end">' + numFp(o.total) + '</td>' +
                '<td class="text-end' + (parcial ? ' txt-vencida' : '') + '">' +
                    numFp(o.recibido) + (parcial ? ' — falta recibir' : '') + '</td>' +
                '<td class="text-end">' + numFp(o.dias, 0) + '</td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] compras:', xhr.status, xhr.responseText);
        $('#tabla_traer_oc tbody').html('<tr><td colspan="7" class="text-danger">' +
                                        'No se pudieron leer las órdenes.</td></tr>');
    });
});

$(document).on('click', '#traer_oc_btn', function () {
    var agregadas = 0;

    $('#tabla_traer_oc .traer-oc-check:checked').each(function () {
        var i = Number($(this).data('i'));
        if (isNaN(i) || !CAND_OC[i]) { return; }
        ORDENES.push(CAND_OC[i]);
        agregadas++;
    });

    if (!agregadas) {
        swalFp({ title: 'No marcaste ninguna', icon: 'info' }, 'modaltraeroc');
        return;
    }

    $('#modaltraeroc').modal('hide');
    pintarOrdenes();
    proponerTotal();
});

/* Propone el total sumando lo enganchado, SIN CONTAR DOS VECES.

   Si una recepcion pertenece a una OC que tambien esta puesta, su valor ya
   esta adentro del total de esa OC: sumar las dos cosas inflaria la deuda.
   Por eso solo se suman las recepciones cuya OC NO esta en la lista -o que
   no tienen OC, que es el caso del ingreso directo-.

   Y se PROPONE, no se impone: si el usuario ya escribio un total, no se le
   toca. El monto que vale es el del papel. */
/* LA MONEDA DE LO ENGANCHADO CONTRA LA MONEDA DE LA FACTURA

   El total se propone SUMANDO montos, y una recepcion o una OC puede estar
   en otra moneda que la que tiene elegida la factura. Sumar 1.099.105 USD
   dentro de una factura en guaranies no da un numero mal por poco: da una
   deuda equivocada por el valor del cambio, y antes no avisaba nada.

   No se cambia nada solo: manda el papel. Se avisa, que es lo que permite
   darse cuenta. */
function monedasDeLoEnganchado() {
    var nombres = [];
    function sumar(m) {
        m = $.trim(String(m || ''));
        if (m !== '' && nombres.indexOf(m) === -1) { nombres.push(m); }
    }
    RECEPCIONES.forEach(function (r) { sumar(r.moneda); });
    ORDENES.forEach(function (o) { sumar(o.moneda); });
    return nombres;
}

/* Devuelve el texto del aviso, o '' si no hay nada que avisar. */
function avisoDeMoneda() {
    var deLaFactura = $.trim($('#codigo_moneda option:selected').text())
                        .replace(/\s*\(base\)\s*$/, '');
    var otras = monedasDeLoEnganchado().filter(function (m) {
        return m !== deLaFactura;
    });

    if (!otras.length) { return ''; }

    return ' <b>Ojo con la moneda:</b> la factura está en ' + txtFp(deLaFactura) +
           ' y lo que enganchaste está en ' + txtFp(otras.join(' y ')) +
           '. El total se suma tal cual, sin convertir: revisá que el número ' +
           'sea el de la factura.';
}

function avisarMonedaSuelta() {
    var aviso = avisoDeMoneda();

    if (aviso) { avisoFp(aviso, 'alert-danger'); return; }

    /* Ya no hay desajuste. Si lo que esta en pantalla es justamente el aviso
       de la moneda, se saca: dejarlo puesto despues de corregir la moneda es
       peor que no haberlo mostrado, porque dice algo que ya no es cierto.
       Cualquier otro aviso se deja en paz. */
    var $caja = $('#fac_aviso');
    if ($caja.is(':visible') && $caja.text().indexOf('Ojo con la moneda') !== -1) {
        $caja.hide().html('');
    }
}

$(document).on('change', '#codigo_moneda', avisarMonedaSuelta);

function proponerTotal() {
    var actual = $.trim(String($('#fac_total').val()));
    if (actual !== '' && Number(actual) !== 0) { return; }

    var conOC = ORDENES.map(function (o) { return String(o.codigo_compras); });
    var total = 0, contadas = 0, salteadas = 0;

    ORDENES.forEach(function (o) { total += Number(o.total) || 0; });

    RECEPCIONES.forEach(function (r) {
        if (r.codigo_compras !== null && r.codigo_compras !== undefined
            && conOC.indexOf(String(r.codigo_compras)) !== -1) {
            salteadas++;
            return;
        }
        total += Number(r.valor) || 0;
        contadas++;
    });

    if (!total) { return; }

    $('#fac_total').val(Math.round(total * 100) / 100);

    var deMoneda = avisoDeMoneda();

    avisoFp('Se propuso el total: <b>' + numFp(total) + '</b>.' +
            (salteadas ? ' No se contaron ' + salteadas + ' recepción(es) cuyo valor ya está dentro ' +
                         'del total de una orden que también enganchaste.' : '') +
            ' Si la factura dice otra cosa, cambialo: manda el papel.' + deMoneda,
            deMoneda ? 'alert-danger' : 'alert-warning');
}


/* =========================================================================
   ABRIR UNA FACTURA
   ========================================================================= */
$(document).on('click', '#tabla_datos .factura-link', function (e) {
    e.preventDefault();
    var cod = $.trim(String($(this).data('id') || ''));
    if (!cod || cod === 'undefined') { return; }
    abrirFactura(cod);
});

function abrirFactura(codigo_factura) {
    $.getJSON(URL_FP + '?op=buscar', { codigo_factura: codigo_factura })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Factura', text: (d && d.error) || 'No se pudo abrir.', icon: 'error' });
            return;
        }
        pintarFactura(d);
        $('#modalfac').modal('show');
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Factura', text: 'No se pudo abrir la factura.', icon: 'error' });
    });
}

function pintarFactura(d) {
    limpiarFactura();

    $('#codigo_factura').val(d.codigo_factura);
    $('#codprov').val(d.codprov);
    $('#fac_prov_elegido').text((d.nomprov || '') + (d.ruc ? ' · ' + d.ruc : ''));
    $('#numero_factura').val(d.numero_factura || '');
    $('#timbrado').val(d.timbrado || '');
    $('#fac_fecha').val(d.fecha ? String(d.fecha).substr(0, 10) : '');
    $('#fecha_vencimiento').val(d.fecha_vencimiento ? String(d.fecha_vencimiento).substr(0, 10) : '');
    $('#fac_observacion').val(d.observacion || '');
    $('#fac_total').val(d.total);
    $('#total_iva').val(d.total_iva);
    $('#total_exento').val(d.total_exento);

    /* El desglose se pide aparte: buscar_factura_proveedor no lo trae, y no
       se reescribio ese procedimiento a proposito -tiene cuatro conjuntos de
       resultados-. Si la llamada falla, el formulario queda igual de usable:
       el desglose simplemente aparece vacio. */
    if (d.codigo_factura) { cargarDesglose(d.codigo_factura); }

    pintarMonedas(d.codigo_tipo_de_monedas);

    $('#fac_titulo').text('Factura ' + (d.numero_factura || '') + ' — ' + (d.nomprov || ''));
    $('#fac_k_saldo').text(numFp(d.saldo) + ' ' + (d.moneda || ''));

    RECEPCIONES = d.recepciones || [];
    ORDENES     = d.compras || [];

    SOLO_LECTURA = !!d.anulada;
    $('#fac_form').find('input, select').not('[name=csrf]').prop('disabled', SOLO_LECTURA);
    $('#fac_btn_guardar').toggle(!SOLO_LECTURA);
    $('#fac_btn_anular').toggle(!d.anulada);

    pintarRecepciones();
    pintarOrdenes();

    if (d.anulada) {
        avisoFp('Esta factura está <b>ANULADA</b> desde el ' + fechaFp(d.fecha_baja, true) +
                (d.anulo ? ' por ' + txtFp(d.anulo) : '') +
                (d.motivo_anulacion ? '.<br>Motivo: ' + txtFp(d.motivo_anulacion) : '.'), 'alert-danger');
    } else if (Number(d.vencida) === 1) {
        avisoFp('<b>Vencida</b> el ' + fechaFp(d.fecha_vencimiento) + ', y todavía debe ' +
                numFp(d.saldo) + '.', 'alert-danger');
    } else if (Number(d.saldo) <= 0) {
        avisoFp('Factura <b>pagada</b>.', 'alert-success');
    }

    /* ---- pagos aplicados ---- */
    var $tp = $('#tabla_fac_pagos tbody').empty();
    (d.pagos || []).forEach(function (p) {
        $tp.append('<tr' + (Number(p.anulado) === 1 ? ' class="text-muted"' : '') + '>' +
            '<td>' + txtFp(p.numero_pago) + '</td>' +
            '<td>' + fechaFp(p.fecha, true) + '</td>' +
            '<td>' + txtFp(p.nombre_tipo_pago || '—') + '</td>' +
            '<td>' + txtFp(p.referencia || '—') + '</td>' +
            '<td class="text-end">' + numFp(p.importe_aplicado) + '</td>' +
            '<td>' + (Number(p.anulado) === 1 ? 'ANULADO' : 'aplicado') + '</td>' +
            '</tr>');
    });

    if (!(d.pagos || []).length) {
        $tp.append('<tr><td colspan="6" class="text-muted">Todavía no recibió ningún pago.</td></tr>');
    }

    $('#fac_bloque_pagos').show();
    $('#fac_k_cargo').text(d.cargo || '—');
    $('#fac_k_alta').text(fechaFp(d.fecha_alta, true));
}


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#fac_btn_guardar', function () {

    var faltan = [];
    if (!$.trim($('#codprov').val()))        { faltan.push('el proveedor'); }
    if (!$.trim($('#numero_factura').val())) { faltan.push('el número de factura'); }
    if (!$('#fac_fecha').val())              { faltan.push('la fecha'); }

    var total = Number($('#fac_total').val());
    if (!total || isNaN(total) || total <= 0) { faltan.push('el total'); }

    if (faltan.length) {
        swalFp({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var iva = Number($('#total_iva').val()) || 0;
    if (iva > total) {
        swalFp({ title: 'El IVA no cierra',
                 text: 'El IVA no puede ser mayor que el total de la factura.', icon: 'warning' });
        return;
    }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_FP + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:              csrfFp(),
            codigo_factura:    $('#codigo_factura').val(),
            codprov:           $('#codprov').val(),
            numero_factura:    $.trim($('#numero_factura').val()),
            timbrado:          $.trim($('#timbrado').val()),
            fecha:             $('#fac_fecha').val(),
            fecha_vencimiento: $('#fecha_vencimiento').val(),
            codigo_moneda:     $('#codigo_moneda').val(),
            total:             $('#fac_total').val(),
            total_iva:         $('#total_iva').val(),
            total_exento:      $('#total_exento').val(),
            gravado_10:        $('#gravado_10').val(),
            iva_10:            $('#iva_10').val(),
            gravado_5:         $('#gravado_5').val(),
            iva_5:             $('#iva_5').val(),
            /* Si se esta EDITANDO una factura cuyo desglose no se pudo leer,
               se avisa que no lo toque. En un alta no aplica: ahi no hay nada
               que perder. */
            desglose_omitido:  ($.trim($('#codigo_factura').val()) !== '' && !FP_DESGLOSE_LEIDO) ? '1' : '',
            observacion:       $.trim($('#fac_observacion').val()),
            recepciones:       RECEPCIONES.map(function (r) { return r.codigo_recepcion; }),
            compras:           ORDENES.map(function (o) { return o.codigo_compras; })
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalFp({ title: 'No se pudo guardar',
                     text: (d && d.error) || 'No se pudo guardar la factura.', icon: 'error' });
            return;
        }
        /* LA FACTURA Y SU DESGLOSE SE GRABAN EN DOS PASOS, y el segundo
           puede fallar solo. Cuando pasa, el servidor manda aviso_desglose:
           la factura ESTA guardada y lo que falta es el desglose. Decir
           "guardada" sin mas seria esconderlo, y decir "no se pudo guardar"
           seria falso y haria que la carguen dos veces. */
        if (d.aviso_desglose) {
            swalFp({
                title: 'Factura ' + (d.numero_factura || '') + ' guardada, sin desglose',
                html: d.aviso_desglose +
                      '<br><br>La factura quedó cargada. Abrila de nuevo y completá el ' +
                      'desglose por tasa cuando puedas: hasta entonces no entra en el ' +
                      'libro de compras separada por tasa.',
                icon: 'warning'
            }).then(function () { abrirFactura(d.codigo_factura); });
            return;
        }

        swalFp({
            title: 'Factura ' + (d.numero_factura || '') + ' guardada',
            html: 'Saldo: <b>' + numFp(d.saldo) + '</b>',
            icon: 'success'
        }).then(function () { abrirFactura(d.codigo_factura); });
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar la factura.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalFp({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   ANULAR

   Con pagos aplicados el procedimiento la rechaza: quedaria plata imputada
   a una factura que el sistema dice que no existe.
   ========================================================================= */
$(document).on('click', '#fac_btn_anular', function () {
    var cf = $.trim($('#codigo_factura').val());
    if (!cf) { return; }

    swalFp({
        title: '¿Anular la factura?',
        html: 'Deja de contar como deuda y las recepciones que cubría vuelven a figurar ' +
              'como sin facturar.<br><small>Si tiene pagos aplicados, primero hay que anular esos pagos.</small>',
        input: 'text', inputLabel: 'Motivo (opcional)',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_FP + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfFp(), codigo_factura: cf, motivo: r.value || '' } })
        .done(function (d) {
            if (!d || !d.success) {
                swalFp({ title: 'No se pudo anular', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            $('#modalfac').modal('hide');
            Swal.fire({ title: 'Factura anulada', icon: 'success', timer: 1600, showConfirmButton: false });
        })
        .fail(function (xhr) {
            console.error('[FacturasProv] anular:', xhr.status, xhr.responseText);
            var m = 'No se pudo anular la factura.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalFp({ title: 'No se pudo anular', text: m, icon: 'error' });
        });
    });
});


/* =========================================================================
   DEUDA POR PROVEEDOR
   ========================================================================= */
$(document).on('click', '#btnsaldos', function () {
    $('#tabla_saldos tbody').html('<tr><td colspan="7" class="text-muted">Cargando…</td></tr>');
    $('#modalsaldos').modal('show');

    $.getJSON(URL_FP + '?op=saldos')
    .done(function (d) {
        var $tb = $('#tabla_saldos tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="7" class="text-danger">' +
                       txtFp((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }
        if (!d.saldos.length) {
            $tb.append('<tr><td colspan="7" class="text-muted">No se le debe nada a nadie.</td></tr>');
            return;
        }

        d.saldos.forEach(function (s) {
            var vencido = Number(s.vencido) > 0;
            $tb.append('<tr class="saldo-fila' + (vencido ? ' fila-vencida' : '') +
                '" style="cursor:pointer" data-prov="' + attrFp(s.codprov) +
                '" data-nombre="' + attrFp(s.nomprov) + '" title="Ver el detalle de sus facturas">' +
                '<td>' + txtFp(s.nomprov) + '</td>' +
                '<td class="text-muted">' + txtFp(s.ruc || '—') + '</td>' +
                '<td>' + txtFp(s.moneda || '—') + '</td>' +
                '<td class="text-end">' + numFp(s.facturas, 0) + '</td>' +
                '<td class="text-end fw-semibold">' + numFp(s.deuda) + '</td>' +
                '<td class="text-end' + (vencido ? ' txt-vencida' : '') + '">' +
                    numFp(s.vencido) + (vencido ? ' VENCIDO' : '') + '</td>' +
                '<td>' + fechaFp(s.vence_primero) + '</td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] saldos:', xhr.status, xhr.responseText);
        $('#tabla_saldos tbody').html('<tr><td colspan="7" class="text-danger">' +
                                      'No se pudo armar la deuda.</td></tr>');
    });
});

/* Tocar un proveedor abre el detalle de LO QUE SE LE DEBE, factura por
   factura, con el saldo y la situacion de cada una.

   Esto no puede salir de la grilla principal: el saldo es una funcion
   escalar y `listar` arma un SELECT DISTINCT con los nomcamp pegados, sin
   lugar para una llamada por fila. Por eso hay una consulta aparte
   -op=facturas-, que es la que responde la pregunta para la que existe
   este modulo: a quien le debo y que esta vencido. */
$(document).on('click', '#tabla_saldos .saldo-fila', function () {
    var codprov = $(this).data('prov');
    var nombre  = $(this).data('nombre');

    $('#saldos_detalle_titulo').text('Facturas pendientes de ' + nombre);
    $('#saldos_detalle').show();
    $('#tabla_saldos_det tbody').html('<tr><td colspan="6" class="text-muted">Cargando…</td></tr>');

    $.getJSON(URL_FP + '?op=facturas', { codprov: codprov, estado: 'PENDIENTES' })
    .done(function (d) {
        var $tb = $('#tabla_saldos_det tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="6" class="text-danger">' +
                       txtFp((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }
        if (!d.facturas.length) {
            $tb.append('<tr><td colspan="6" class="text-muted">No le queda nada pendiente.</td></tr>');
            return;
        }

        d.facturas.forEach(function (f) {
            var vencida = f.situacion === 'VENCIDA';
            $tb.append('<tr class="factura-det' + (vencida ? ' fila-vencida' : '') +
                '" style="cursor:pointer" data-id="' + attrFp(f.codigo_factura) + '">' +
                '<td>' + txtFp(f.numero_factura) + '</td>' +
                '<td>' + fechaFp(f.fecha) + '</td>' +
                '<td>' + fechaFp(f.fecha_vencimiento) + '</td>' +
                '<td class="sit-' + attrFp(String(f.situacion).split(' ')[0]) + '">' +
                    txtFp(f.situacion) +
                    (f.dias_para_vencer !== null && f.dias_para_vencer !== undefined
                        ? ' (' + numFp(f.dias_para_vencer, 0) + ' días)' : '') + '</td>' +
                '<td class="text-end">' + numFp(f.total) + '</td>' +
                '<td class="text-end fw-semibold">' + numFp(f.saldo) + '</td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] facturas:', xhr.status, xhr.responseText);
        $('#tabla_saldos_det tbody').html('<tr><td colspan="6" class="text-danger">' +
                                          'No se pudieron leer las facturas.</td></tr>');
    });
});

/* Del detalle se puede saltar directo a la factura. */
$(document).on('click', '#tabla_saldos_det .factura-det', function () {
    var cf = $(this).data('id');
    $('#modalsaldos').modal('hide');
    setTimeout(function () { abrirFactura(cf); }, 400);
});


/* =========================================================================
   RECEPCIONES SIN FACTURAR (todas)

   Mercaderia que ya entro y que nadie facturo: plata que el proveedor va a
   reclamar tarde o temprano.
   ========================================================================= */
$(document).on('click', '#btnsinfacturar', function () {
    $('#tabla_rec tbody').html('<tr><td colspan="8" class="text-muted">Cargando…</td></tr>');
    $('#modalrec').modal('show');

    $.getJSON(URL_FP + '?op=recepciones')
    .done(function (d) {
        var $tb = $('#tabla_rec tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="8" class="text-danger">' +
                       txtFp((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }
        if (!d.recepciones.length) {
            $tb.append('<tr><td colspan="8" class="text-muted">' +
                       'Está todo facturado.</td></tr>');
            return;
        }

        d.recepciones.forEach(function (r) {
            var viejo = Number(r.dias_sin_facturar) > 30;
            $tb.append('<tr' + (viejo ? ' class="fila-vencida"' : '') + '>' +
                '<td>' + txtFp(r.numero_rm || r.codigo_recepcion) + '</td>' +
                '<td>' + fechaFp(r.fecha) + '</td>' +
                '<td>' + txtFp(r.nomprov || '—') + '</td>' +
                '<td>' + txtFp(r.numero_remito || '—') + '</td>' +
                '<td>' + txtFp(r.numero_oc || '—') + '</td>' +
                '<td>' + txtFp(r.moneda || '—') + '</td>' +
                '<td class="text-end">' + numFp(r.valor) + '</td>' +
                '<td class="text-end' + (viejo ? ' txt-vencida' : '') + '">' +
                    numFp(r.dias_sin_facturar, 0) + (viejo ? ' — hace rato' : '') + '</td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[FacturasProv] sin facturar:', xhr.status, xhr.responseText);
        $('#tabla_rec tbody').html('<tr><td colspan="8" class="text-danger">' +
                                   'No se pudieron leer las recepciones.</td></tr>');
    });
});

/* =========================================================================
   EL DESGLOSE POR TASA DE IVA

   Para el libro de compras y el Formulario 120 hacen falta las gravadas al
   10% y al 5% SEPARADAS con su IVA. La factura guardaba un solo total_iva, y
   de un numero solo no se puede deducir el reparto.

   Es opcional: una factura sin desglosar se guarda igual y queda marcada como
   tal en dbo.vw_libro_compras. Mejor una factura cargada sin desglose que una
   factura sin cargar.
   ========================================================================= */

function numFP(sel) { var v = Number($(sel).val()); return isNaN(v) ? 0 : v; }

/* Avisa si el desglose no cuadra, y NO impide guardar.

   El procedimiento de la base si lo impide -ahi no puede entrar algo que no
   cuadre-, pero desde aca se avisa mientras se escribe: lo normal es que no
   cuadre a mitad de la carga, y un cartel rojo por cada tecla no sirve. */
function revisarDesglose() {
    var g10 = numFP('#gravado_10'), i10 = numFP('#iva_10');
    var g5  = numFP('#gravado_5'),  i5  = numFP('#iva_5');
    var total = numFP('#fac_total'), iva = numFP('#total_iva'), exe = numFP('#total_exento');

    var $av = $('#fac_desglose_aviso').removeClass('alert-success alert-warning alert-danger');

    if (g10 === 0 && i10 === 0 && g5 === 0 && i5 === 0) { $av.hide(); return; }

    var problemas = [];

    if (Math.abs((i10 + i5) - iva) > 1) {
        problemas.push('IVA 10% más IVA 5% da <b>' + (i10 + i5).toLocaleString('es-PY') +
                       '</b> y la factura declara <b>' + iva.toLocaleString('es-PY') + '</b>.');
    }

    var suma = g10 + i10 + g5 + i5 + exe;
    if (Math.abs(suma - total) > 1) {
        problemas.push('Las bases más el IVA más el exento dan <b>' + suma.toLocaleString('es-PY') +
                       '</b> y el total es <b>' + total.toLocaleString('es-PY') + '</b>.');
    }

    /* Coherencia de cada tasa. Dos guaranies de tolerancia, igual que el
       procedimiento: el redondeo de cada linea de la factura se acumula. */
    if (g10 > 0 && Math.abs(i10 - g10 * 0.10) > 2) {
        problemas.push('Para una base de ' + g10.toLocaleString('es-PY') +
                       ' el IVA al 10% sería <b>' + Math.round(g10 * 0.10).toLocaleString('es-PY') + '</b>.');
    }
    if (g5 > 0 && Math.abs(i5 - g5 * 0.05) > 2) {
        problemas.push('Para una base de ' + g5.toLocaleString('es-PY') +
                       ' el IVA al 5% sería <b>' + Math.round(g5 * 0.05).toLocaleString('es-PY') + '</b>.');
    }

    if (problemas.length === 0) {
        $av.addClass('alert-success').show().html('El desglose cuadra con el total y con el IVA.');
    } else {
        $av.addClass('alert-warning').show()
           .html('<b>El desglose todavía no cuadra:</b><br>' + problemas.join('<br>'));
    }
}

$(document).on('input', '#gravado_10, #iva_10, #gravado_5, #iva_5, #fac_total, #total_iva, #total_exento',
    function () { revisarDesglose(); });

/* Al escribir una base se calcula su IVA. Se puede pisar a mano: alguna
   factura viene con un redondeo propio y hay que poder copiarla tal cual. */
$(document).on('input', '#gravado_10', function () {
    var g = numFP('#gravado_10');
    if (g > 0) { $('#iva_10').val(Math.round(g * 0.10)); }
    revisarDesglose();
});
$(document).on('input', '#gravado_5', function () {
    var g = numFP('#gravado_5');
    if (g > 0) { $('#iva_5').val(Math.round(g * 0.05)); }
    revisarDesglose();
});

/* "Todo al 10%": el caso de siempre. De lo gravado -el total menos el
   exento- saca la base y el IVA, sabiendo que en Paraguay el precio ya
   incluye el IVA: la base es el gravado dividido 1.1. */
$(document).on('click', '#fac_btn_todo10', function () {
    var total = numFP('#fac_total'), exe = numFP('#total_exento');
    var gravado = total - exe;

    if (gravado <= 0) {
        $('#fac_desglose_aviso').removeClass('alert-success alert-warning')
            .addClass('alert-danger').show()
            .html('Cargá primero el total de la factura.');
        return;
    }

    var base = Math.round(gravado / 1.1);
    $('#gravado_10').val(base);
    $('#iva_10').val(gravado - base);
    $('#gravado_5').val('');
    $('#iva_5').val('');

    /* El IVA total de la cabecera se acomoda al desglose: si no, quedan
       diciendo dos cosas distintas y el que no cuadra es el libro. */
    $('#total_iva').val(gravado - base);

    revisarDesglose();
});

/* EN TRUE SOLO CUANDO EL DESGLOSE SE PUDO LEER DE VERDAD.

   Sin esta bandera habia un camino de PERDIDA DE DATOS silenciosa, y casi
   pasa: si la lectura falla -el 2026-11-05 fallaba porque el procedimiento
   buscar_desglose_factura_proveedor no se habia creado- los cuatro campos
   quedan vacios, y al guardar esa misma factura los cuatro vacios viajan y
   le BORRAN el desglose que tenia.

   La factura se veria igual de bien y el dato ya no estaria. Asi que cuando
   la lectura falla, el guardado no toca el desglose: manda la bandera
   desglose_omitido y el controlador lo deja como esta. */
var FP_DESGLOSE_LEIDO = false;

function cargarDesglose(codigo_factura) {
    FP_DESGLOSE_LEIDO = false;

    $.ajax({ url: URL_FP + '?op=desglose', type: 'GET', dataType: 'json',
             data: { codigo_factura: codigo_factura } })
    .done(function (d) {
        if (!d || !d.success || !d.desglose) { avisarDesgloseNoLeido(); return; }

        var x = d.desglose;
        $('#gravado_10').val(x.gravado_10 === null ? '' : x.gravado_10);
        $('#iva_10').val(    x.iva_10     === null ? '' : x.iva_10);
        $('#gravado_5').val( x.gravado_5  === null ? '' : x.gravado_5);
        $('#iva_5').val(     x.iva_5      === null ? '' : x.iva_5);

        FP_DESGLOSE_LEIDO = true;
        revisarDesglose();
    })
    .fail(function (xhr) {
        /* El 401 lo toma el manejador global de html/sesion_vencida.js. */
        if (xhr && xhr.status === 401) { return; }
        avisarDesgloseNoLeido();
    });
}

/* Se dice en pantalla, no en la consola: el usuario tiene que saber que esos
   cuatro campos vacios NO significan "esta factura no tiene desglose". */
function avisarDesgloseNoLeido() {
    $('#gravado_10, #iva_10, #gravado_5, #iva_5').val('');
    $('#fac_desglose_aviso')
        .removeClass('alert-success alert-warning')
        .addClass('alert-danger').show()
        .html('<b>No se pudo leer el desglose de esta factura.</b> Los cuatro campos ' +
              'están vacíos porque no se pudieron leer, no porque la factura no tenga ' +
              'desglose. Si guardás así, el desglose <b>no se toca</b>: queda como estaba.');
}
