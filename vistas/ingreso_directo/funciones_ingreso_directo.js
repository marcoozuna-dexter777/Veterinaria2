/* =========================================================================
   INGRESO DE MERCADERIA SIN OC - JS del modulo

   Mercaderia que entra al stock sin pasar por el circuito de compras.

   Usa las MISMAS tablas que la Recepcion de Mercaderias -con la OC en
   NULL-, asi que el kardex, la anulacion que devuelve el stock y el
   vinculo con la factura del proveedor funcionan igual, sin nada
   duplicado.

   Esta pantalla NO usa la grilla generica: el listado sale de
   buscar_ingresos_directos, que filtra por origen='DIRECTO'. `listar` no
   sabe de esa columna y mostraria tambien las recepciones con OC.

   Necesita jQuery, Bootstrap, SweetAlert2 y el HTML de index.php +
   formulario_ingreso_directo.php.
   ========================================================================= */

var URL_IN = '../../controladores/ingreso_directo.php';

var LINEAS  = [];     // lo que se esta ingresando
var MONEDAS = [];
var ULTIMOS = [];     // el ultimo resultado de la busqueda de productos
var SOLO_LECTURA = false;

function attrIn(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtIn(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numIn(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaIn(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISOIn() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

function csrfIn() { return $('#ing_csrf').val(); }

function swalIn(opciones) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById('modaling');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

function avisoIn(html, clase) {
    $('#ing_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
                   .addClass(clase || 'alert-info').html(html).show();
}


/* =========================================================================
   ARRANQUE Y LISTADO
   ========================================================================= */
$(document).ready(function () {
    $.getJSON(URL_IN + '?op=arranque')
    .done(function (d) { if (d && d.success) { MONEDAS = d.monedas || []; } })
    .fail(function (xhr) { console.error('[Ingreso] arranque:', xhr.status, xhr.responseText); });

    cargarListado();
});

function cargarListado() {
    $('#tabla_ingresos tbody').html('<tr><td colspan="9" class="text-muted py-3">Cargando…</td></tr>');

    $.getJSON(URL_IN + '?op=listar', {
        codprov: $('#filtro_codprov').val(),
        desde:   $('#filtro_desde').val(),
        hasta:   $('#filtro_hasta').val()
    })
    .done(function (d) {
        var $tb = $('#tabla_ingresos tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="9" class="text-danger py-3">' +
                       txtIn((d && d.error) || 'No se pudo leer el listado.') + '</td></tr>');
            return;
        }
        if (!d.ingresos.length) {
            $tb.append('<tr><td colspan="9" class="text-muted py-4 text-center">' +
                       'No hay ingresos sin OC con esos filtros.</td></tr>');
            $('#ing_pie_listado').text('Sin resultados.');
            return;
        }

        var total = 0;
        d.ingresos.forEach(function (r) {
            total += Number(r.valor) || 0;
            $tb.append('<tr>' +
                '<td><a href="#" class="ingreso-link" data-id="' + attrIn(r.numero_rm) + '">' +
                    txtIn(r.numero_rm) + '</a></td>' +
                '<td>' + fechaIn(r.fecha) + '</td>' +
                '<td>' + txtIn(r.nomprov || '—') + '</td>' +
                '<td>' + txtIn(r.nombre_almacen || '—') + '</td>' +
                '<td>' + txtIn(r.numero_remito || '—') + '</td>' +
                '<td class="text-end">' + numIn(r.lineas, 0) + '</td>' +
                '<td class="text-end">' + numIn(r.valor) + ' <span class="text-muted">' +
                    txtIn(r.moneda || '') + '</span></td>' +
                '<td>' + (Number(r.facturado) === 1
                    ? '<span class="text-success">facturado</span>'
                    : '<span class="txt-falta">sin facturar</span>') + '</td>' +
                '<td class="text-muted">' + txtIn(r.cargo || '—') + '</td>' +
                '</tr>');
        });

        $('#ing_pie_listado').html(d.ingresos.length + ' ingreso(s). ' +
            'Los que dicen <b>sin facturar</b> son mercadería que ya entró y que todavía ' +
            'no está en ninguna factura de proveedor.');
    })
    .fail(function (xhr) {
        console.error('[Ingreso] listar:', xhr.status, xhr.responseText);
        $('#tabla_ingresos tbody').html('<tr><td colspan="9" class="text-danger py-3">' +
                                        'No se pudo leer el listado.</td></tr>');
    });
}

$(document).on('click', '#btnfiltrar', cargarListado);

$(document).on('click', '#btnlimpiar', function () {
    $('#filtro_codprov, #filtro_prov, #filtro_desde, #filtro_hasta').val('');
    $('#filtro_prov_resultados').empty();
    cargarListado();
});

$(document).on('click', '#filtro_prov_limpiar', function () {
    $('#filtro_codprov, #filtro_prov').val('');
    $('#filtro_prov_resultados').empty();
    cargarListado();
});


/* =========================================================================
   BUSCADOR DE PROVEEDORES

   El mismo para el filtro del listado y para la cabecera del ingreso: lo
   que cambia es donde deja el resultado.
   ========================================================================= */
function buscadorProveedor(idInput, idResultados, idHidden, idEtiqueta, alElegir) {
    var t = null;

    $(document).on('input', idInput, function () {
        var texto = $.trim($(this).val());
        clearTimeout(t);
        if (texto.length < 2) { $(idResultados).empty(); return; }

        /* Se espera a que deje de tipear: sin esto sale una consulta por
           tecla. */
        t = setTimeout(function () {
            $.getJSON(URL_IN + '?op=proveedores', { q: texto })
            .done(function (d) {
                var $r = $(idResultados).empty();
                if (!d || !d.success || !d.proveedores.length) {
                    $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                    return;
                }
                d.proveedores.forEach(function (p) {
                    $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small" ' +
                        'data-prov="' + attrIn(p.codprov) + '" data-nombre="' + attrIn(p.nomprov) + '">' +
                        txtIn(p.nomprov) +
                        '<span class="text-muted">' + (p.ruc ? ' · ' + txtIn(p.ruc) : '') + '</span>' +
                        '</button>');
                });
            })
            .fail(function (xhr) { console.error('[Ingreso] proveedores:', xhr.status, xhr.responseText); });
        }, 300);
    });

    $(document).on('click', idResultados + ' button', function () {
        var id = $(this).data('prov'), nombre = $(this).data('nombre');
        $(idHidden).val(id);
        $(idInput).val(nombre);
        $(idResultados).empty();
        if (idEtiqueta) { $(idEtiqueta).text(nombre); }
        if (typeof alElegir === 'function') { alElegir(id, nombre); }
    });
}

buscadorProveedor('#filtro_prov', '#filtro_prov_resultados', '#filtro_codprov', null, cargarListado);
buscadorProveedor('#ing_prov_buscar', '#ing_prov_resultados', '#ing_codprov', '#ing_prov_elegido', null);


/* =========================================================================
   NUEVO INGRESO
   ========================================================================= */
function pintarMonedasIn(seleccionada) {
    var html = '';
    MONEDAS.forEach(function (m) {
        var sel = (seleccionada !== undefined && seleccionada !== null && seleccionada !== '')
            ? String(m.codigo_tipo_de_monedas) === String(seleccionada)
            : Number(m.es_base) === 1;
        html += '<option value="' + attrIn(m.codigo_tipo_de_monedas) + '"' + (sel ? ' selected' : '') + '>' +
                txtIn(m.nombre_tipo_de_monedas) + (Number(m.es_base) === 1 ? ' (base)' : '') + '</option>';
    });
    $('#ing_moneda').html(html || '<option value="">(no hay monedas)</option>');
    $('#ing_moneda_txt').text($('#ing_moneda option:selected').text() || '—');
}

$(document).on('change', '#ing_moneda', function () {
    $('#ing_moneda_txt').text($('#ing_moneda option:selected').text() || '—');
});

function limpiarIngreso() {
    LINEAS = []; ULTIMOS = []; SOLO_LECTURA = false;

    $('#codigo_recepcion, #ing_numero, #ing_codprov').val('');
    $('#ing_prov_buscar, #ing_remito, #ing_observacion, #ing_prod_buscar').val('');
    $('#ing_prov_elegido').text('—');
    $('#ing_prov_resultados, #ing_prod_resultados').empty();
    $('#ing_almacen').val('');
    $('#ing_fecha').val(hoyISOIn());
    $('#ing_aviso').hide();
    $('#ing_form').find('input, select').prop('disabled', false);
    $('#ing_prod_buscar').prop('disabled', true);
    pintarMonedasIn(null);
    pintarLineas();
    recalcular();
}

$(document).on('click', '#btnnuevo', function () {
    /* Si el arranque todavia no volvio, el combo de monedas quedaria vacio
       y el ingreso entraria sin moneda. Se pide de nuevo antes de abrir. */
    if (!MONEDAS.length) {
        $.getJSON(URL_IN + '?op=arranque').done(function (d) {
            if (d && d.success) { MONEDAS = d.monedas || []; pintarMonedasIn(null); }
        });
    }

    limpiarIngreso();
    $('#ing_titulo').text('Ingreso de mercadería sin OC');
    $('#ing_btn_anular').hide();
    $('#ing_btn_guardar').show();
    $('#modaling').modal('show');
    setTimeout(function () { $('#ing_prov_buscar').trigger('focus'); }, 300);
});

/* El buscador de productos se habilita recien con el deposito elegido: el
   stock que se muestra al lado de cada producto es el de ESE deposito. */
$(document).on('change', '#ing_almacen', function () {
    var alm = $(this).val();
    $('#ing_prod_buscar').prop('disabled', !alm || SOLO_LECTURA);
    if (alm) { setTimeout(function () { $('#ing_prod_buscar').trigger('focus'); }, 100); }
});


/* =========================================================================
   PRODUCTOS
   ========================================================================= */
var tProdIn = null;

$(document).on('input', '#ing_prod_buscar', function () {
    var texto = $.trim($(this).val());
    var alm   = $('#ing_almacen').val();
    clearTimeout(tProdIn);

    if (!alm || texto.length < 2) { $('#ing_prod_resultados').empty(); ULTIMOS = []; return; }

    tProdIn = setTimeout(function () {
        $.getJSON(URL_IN + '?op=productos', { q: texto, codigo_almacen: alm })
        .done(function (d) {
            var $r = $('#ing_prod_resultados').empty();

            if (!d || !d.success) {
                $r.append('<div class="list-group-item small text-danger">' +
                          txtIn((d && d.error) || 'No se pudo buscar.') + '</div>');
                return;
            }

            ULTIMOS = d.productos || [];

            if (!ULTIMOS.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados para «' +
                          txtIn(texto) + '».</div>');
                return;
            }

            ULTIMOS.forEach(function (p, i) {
                var servicio = Number(p.gestiona_stock) === 0;
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small ing-prod" ' +
                    'data-i="' + i + '">' +
                    '<div class="d-flex align-items-center">' +
                      '<span>' + (p.codigo_barras ? '<b>' + txtIn(p.codigo_barras) + '</b> · ' : '') +
                        txtIn(p.nombre) + '</span>' +
                      '<span class="ms-auto text-muted">último costo: <b>' +
                        numIn(p.costo_promedio) + '</b></span>' +
                    '</div>' +
                    '<div class="text-muted">' +
                      (servicio ? '<span class="txt-falta">es un servicio: no lleva stock</span>'
                                : 'stock en este depósito: ' + numIn(p.stock)) +
                      (Number(p.pide_lote) === 1 ? ' · <b>pide lote</b>' : '') +
                    '</div></button>');
            });
        })
        .fail(function (xhr) {
            console.error('[Ingreso] productos:', xhr.status, xhr.responseText);
            $('#ing_prod_resultados').html('<div class="list-group-item small text-danger">' +
                                           'No se pudo buscar el producto.</div>');
        });
    }, 300);
});

$(document).on('click', '.ing-prod', function () {
    var i = Number($(this).data('i'));
    if (isNaN(i) || !ULTIMOS[i]) { return; }
    var p = ULTIMOS[i];

    $('#ing_prod_buscar').val('');
    $('#ing_prod_resultados').empty();

    /* Un servicio no lleva stock: ingresarlo no haria nada y dejaria una
       linea que no se entiende despues. */
    if (Number(p.gestiona_stock) === 0) {
        swalIn({
            title: 'Ese producto no lleva stock',
            html: '<b>' + txtIn(p.nombre) + '</b> está marcado como servicio.<br>' +
                  '<small>Un servicio se cobra, no se guarda en el depósito.</small>',
            icon: 'warning'
        });
        return;
    }

    /* Si ya esta, se le suma una unidad en vez de repetir la linea: la
       base rechaza el mismo producto dos veces con el mismo lote. */
    var ya = -1;
    LINEAS.forEach(function (l, j) {
        if (String(l.codigo_producto) === String(p.codigo_producto) && !$.trim(String(l.numero_lote))) {
            ya = j;
        }
    });

    if (ya >= 0) {
        LINEAS[ya].cantidad = Number(LINEAS[ya].cantidad) + 1;
    } else {
        LINEAS.push({
            codigo_producto:   p.codigo_producto,
            nombre:            p.nombre,
            unidad:            p.unidad,
            pide_lote:         Number(p.pide_lote),
            cantidad:          1,
            /* El ultimo costo conocido como propuesta: casi siempre es el
               correcto, y si cambio se corrige en la linea. */
            precio:            Number(p.costo_promedio) || 0,
            numero_lote:       '',
            fecha_vencimiento: ''
        });
    }

    pintarLineas();
    recalcular();
    setTimeout(function () { $('#ing_prod_buscar').trigger('focus'); }, 60);
});


/* =========================================================================
   LA TABLA
   ========================================================================= */
function pintarLineas() {
    var $tb = $('#tabla_ing_lineas tbody').empty();

    if (!LINEAS.length) {
        $tb.append('<tr><td colspan="8" class="text-center text-muted py-4">' +
                   'Elegí el depósito y empezá a agregar productos.</td></tr>');
        $('#ing_pie_lineas').text('Todavía no agregaste ningún producto.');
        return;
    }

    LINEAS.forEach(function (l, i) {
        var totalLinea = Number(l.cantidad) * Number(l.precio);
        var faltaLote  = l.pide_lote === 1 && !$.trim(String(l.numero_lote));

        var $tr = $('<tr>', { 'data-i': i, 'class': faltaLote ? 'falta-lote' : '' });

        /* El aviso se dibuja SIEMPRE y se muestra u oculta segun haga falta.
           Antes se dibujaba solo si el lote faltaba en ese momento, y nunca
           se borraba: al escribir el lote el renglon dejaba de estar en rojo
           pero la frase seguia diciendo que faltaba. */
        $tr.append('<td>' + txtIn(l.nombre) +
            '<div class="txt-falta" style="font-size:.75rem' +
            (faltaLote ? '' : ';display:none') + '">' +
            'Este producto se maneja por lote: falta el número de lote.</div>' + '</td>');
        $tr.append('<td>' + txtIn(l.unidad || '—') + '</td>');

        if (SOLO_LECTURA) {
            $tr.append('<td class="text-end">' + numIn(l.cantidad, 0) + '</td>');
            $tr.append('<td class="text-end">' + numIn(l.precio) + '</td>');
            $tr.append('<td>' + txtIn(l.numero_lote || '—') + '</td>');
            $tr.append('<td>' + fechaIn(l.fecha_vencimiento) + '</td>');
            $tr.append('<td class="text-end fw-semibold">' + numIn(totalLinea) + '</td>');
            $tr.append('<td></td>');
        } else {
            /* La cantidad va con step=1: la columna de la base es INT, igual
               que en toda la cadena de compras. El controlador rechaza un
               decimal en vez de truncarlo en silencio. */
            $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm cant" ' +
                       'min="1" step="1" value="' + attrIn(l.cantidad) + '"></td>');
            $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm precio" ' +
                       'min="0" step="any" value="' + attrIn(l.precio) + '"></td>');
            $tr.append('<td><input type="text" class="form-control form-control-sm lote" maxlength="50" ' +
                       'value="' + attrIn(l.numero_lote) + '"></td>');
            $tr.append('<td><input type="date" class="form-control form-control-sm venc" ' +
                       'value="' + attrIn(l.fecha_vencimiento) + '"></td>');
            $tr.append('<td class="text-end fw-semibold">' + numIn(totalLinea) + '</td>');
            $tr.append('<td><button type="button" class="btn btn-sm btn-link text-danger p-0 quitar" ' +
                       'title="Quitar">&times;</button></td>');
        }

        $tb.append($tr);
    });

    $('#ing_pie_lineas').text(LINEAS.length + ' producto(s) en el ingreso.');
}

/* Se repinta solo la fila tocada y los totales: repintar la tabla entera
   mientras se tipea le saca el foco al campo. */
$(document).on('input change',
    '#tabla_ing_lineas input.cant, #tabla_ing_lineas input.precio, ' +
    '#tabla_ing_lineas input.lote, #tabla_ing_lineas input.venc', function () {

    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !LINEAS[i]) { return; }

    LINEAS[i].cantidad          = Number($tr.find('.cant').val())   || 0;
    LINEAS[i].precio            = Number($tr.find('.precio').val()) || 0;
    LINEAS[i].numero_lote       = $tr.find('.lote').val();
    LINEAS[i].fecha_vencimiento = $tr.find('.venc').val();

    $tr.find('td').eq(6).text(numIn(LINEAS[i].cantidad * LINEAS[i].precio));

    var faltaLote = LINEAS[i].pide_lote === 1 && !$.trim(String(LINEAS[i].numero_lote));
    $tr.toggleClass('falta-lote', faltaLote);
    $tr.find('.txt-falta').toggle(faltaLote);

    recalcular();
});

$(document).on('click', '#tabla_ing_lineas .quitar', function () {
    var i = Number($(this).closest('tr').data('i'));
    if (isNaN(i)) { return; }
    LINEAS.splice(i, 1);
    pintarLineas();
    recalcular();
});

function recalcular() {
    var total = 0, unidades = 0;
    LINEAS.forEach(function (l) {
        total    += Number(l.cantidad) * Number(l.precio);
        unidades += Number(l.cantidad);
    });

    $('#ing_k_total').text(numIn(Math.round(total * 100) / 100));
    $('#ing_k_lineas').text(numIn(LINEAS.length, 0));
    $('#ing_k_unidades').text(numIn(unidades, 0));
}


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#ing_btn_guardar', function () {

    var faltan = [];
    if (!$.trim($('#ing_codprov').val())) { faltan.push('el proveedor'); }
    if (!$('#ing_almacen').val())         { faltan.push('el depósito'); }
    if (!LINEAS.length)                   { faltan.push('al menos un producto'); }

    if (faltan.length) {
        swalIn({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var malas = LINEAS.filter(function (l) {
        return !(Number(l.cantidad) > 0) || Number(l.cantidad) % 1 !== 0 || !(Number(l.precio) >= 0);
    });

    if (malas.length) {
        swalIn({
            title: 'Revisá las cantidades',
            html: 'Las cantidades tienen que ser <b>números enteros mayores que cero</b>, y el precio ' +
                  'no puede quedar vacío.<br><small>Toda la cadena de compras trabaja por unidades.</small>',
            icon: 'warning'
        });
        return;
    }

    /* El lote lo exige la base, no la pantalla: si el producto se maneja
       por lote, RegistrarMovimiento lo rechaza. Se avisa antes para no
       hacerle perder el viaje. */
    var sinLote = LINEAS.filter(function (l) {
        return l.pide_lote === 1 && !$.trim(String(l.numero_lote));
    });

    if (sinLote.length) {
        swalIn({
            title: 'Falta el lote',
            html: 'Estos productos se manejan por lote y no tienen número:' +
                  '<ul class="text-start small mt-2">' +
                  sinLote.map(function (l) { return '<li>' + txtIn(l.nombre) + '</li>'; }).join('') +
                  '</ul><small>La base va a rechazar el ingreso igual.</small>',
            icon: 'error'
        });
        return;
    }

    var total = 0;
    LINEAS.forEach(function (l) { total += Number(l.cantidad) * Number(l.precio); });

    var $b = $(this);

    swalIn({
        title: 'Ingresar al stock',
        html: 'Van a entrar <b>' + LINEAS.length + '</b> producto(s) por <b>' + numIn(total) +
              '</b> al depósito elegido.<br>' +
              '<small>Esto actualiza el costo promedio. Si está mal, se anula y el stock vuelve.</small>',
        icon: 'question', showCancelButton: true,
        confirmButtonText: 'Ingresar', cancelButtonText: 'Volver'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $b.prop('disabled', true);

        $.ajax({
            url: URL_IN + '?op=guardar', type: 'POST', dataType: 'json',
            data: {
                csrf:           csrfIn(),
                codprov:        $('#ing_codprov').val(),
                codigo_almacen: $('#ing_almacen').val(),
                fecha:          $('#ing_fecha').val(),
                numero_remito:  $.trim($('#ing_remito').val()),
                codigo_moneda:  $('#ing_moneda').val(),
                observacion:    $.trim($('#ing_observacion').val()),
                lineas: LINEAS.map(function (l) {
                    return {
                        codigo_producto:   l.codigo_producto,
                        cantidad:          l.cantidad,
                        precio:            l.precio,
                        numero_lote:       l.numero_lote || '',
                        fecha_vencimiento: l.fecha_vencimiento || ''
                    };
                })
            }
        })
        .done(function (d) {
            if (!d || !d.success) {
                swalIn({ title: 'No se pudo ingresar',
                         text: (d && d.error) || 'No se pudo registrar el ingreso.', icon: 'error' });
                return;
            }
            $('#modaling').modal('hide');
            Swal.fire({
                title: 'Ingreso ' + d.numero_rm,
                html: 'Entraron <b>' + numIn(d.valor) + '</b> al depósito.<br>' +
                      '<small>Para registrar la deuda, cargá la factura en <b>Facturas de Proveedor</b>: ' +
                      'este ingreso va a aparecer en «Traer de una recepción».</small>',
                icon: 'success'
            }).then(cargarListado);
        })
        .fail(function (xhr) {
            console.error('[Ingreso] guardar:', xhr.status, xhr.responseText);
            var m = 'No se pudo registrar el ingreso.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalIn({ title: 'No se pudo ingresar', text: m, icon: 'error' });
        })
        .always(function () { $b.prop('disabled', false); });
    });
});


/* =========================================================================
   ABRIR UN INGRESO (solo lectura)
   ========================================================================= */
$(document).on('click', '.ingreso-link', function (e) {
    e.preventDefault();
    var numero = $.trim(String($(this).data('id') || ''));
    if (!numero) { return; }
    abrirIngreso(numero);
});

function abrirIngreso(numero) {
    $.getJSON(URL_IN + '?op=buscar', { numero_rm: numero })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Ingreso', text: (d && d.error) || 'No se pudo abrir.', icon: 'error' });
            return;
        }
        pintarIngresoGuardado(d);
        $('#modaling').modal('show');
    })
    .fail(function (xhr) {
        console.error('[Ingreso] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Ingreso', text: 'No se pudo abrir el ingreso.', icon: 'error' });
    });
}

function pintarIngresoGuardado(d) {
    limpiarIngreso();
    SOLO_LECTURA = true;

    $('#codigo_recepcion').val(d.codigo_recepcion);
    $('#ing_numero').val(d.numero_rm);
    $('#ing_titulo').text('Ingreso ' + (d.numero_rm || ''));

    $('#ing_codprov').val(d.codprov);
    $('#ing_prov_buscar').val(d.nomprov || '');
    $('#ing_prov_elegido').text((d.nomprov || '') + (d.ruc ? ' · ' + d.ruc : ''));
    $('#ing_almacen').val(d.codigo_almacen);
    $('#ing_fecha').val(d.fecha ? String(d.fecha).substr(0, 10) : '');
    $('#ing_remito').val(d.numero_remito || '');
    $('#ing_observacion').val(d.observacion || '');

    pintarMonedasIn(d.codigo_tipo_de_monedas);

    LINEAS = (d.detalle || []).map(function (l) {
        return {
            codigo_producto:   l.codigo_producto,
            nombre:            l.nombre_producto,
            unidad:            l.unidad,
            pide_lote:         0,
            cantidad:          Number(l.cantidad),
            precio:            Number(l.precio),
            numero_lote:       l.numero_lote || '',
            fecha_vencimiento: l.fecha_vencimiento ? String(l.fecha_vencimiento).substr(0, 10) : ''
        };
    });

    /* Un ingreso no se edita: se anula y el stock vuelve. */
    $('#ing_form').find('input, select').prop('disabled', true);
    $('#ing_btn_guardar').hide();
    $('#ing_btn_anular').toggle(Number(d.anulado) !== 1);

    if (Number(d.anulado) === 1) {
        avisoIn('Este ingreso está <b>ANULADO</b> desde el ' + fechaIn(d.fecha_baja, true) +
                '.<br>El stock volvió a salir del depósito.', 'alert-danger');
    } else if (d.en_factura) {
        avisoIn('Esta mercadería ya está en la factura <b>' + txtIn(d.en_factura) + '</b>. ' +
                'Para anular el ingreso, primero hay que sacarla de esa factura.', 'alert-warning');
    } else {
        avisoIn('Un ingreso no se edita. Si está mal, <b>anulalo</b>: el stock vuelve a salir. ' +
                'Todavía no está en ninguna factura.', 'alert-info');
    }

    pintarLineas();
    recalcular();
}


/* =========================================================================
   ANULAR

   Es el MISMO procedimiento que anula una recepcion con OC: el stock sale
   leyendo los movimientos originales, al mismo lote y al mismo costo.
   ========================================================================= */
$(document).on('click', '#ing_btn_anular', function () {
    var cr = $.trim($('#codigo_recepcion').val());
    if (!cr) { return; }

    swalIn({
        title: '¿Anular el ingreso?',
        html: 'La mercadería vuelve a salir del depósito, al mismo lote y al mismo costo.<br>' +
              '<small>Si algo de eso ya se vendió o se usó, la base no va a dejar anularlo.</small>',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_IN + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfIn(), codigo_recepcion: cr } })
        .done(function (d) {
            if (!d || !d.success) {
                swalIn({ title: 'No se pudo anular', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            $('#modaling').modal('hide');
            Swal.fire({ title: 'Ingreso anulado', text: 'El stock volvió a salir del depósito.',
                        icon: 'success', timer: 2000, showConfirmButton: false })
                .then(cargarListado);
        })
        .fail(function (xhr) {
            console.error('[Ingreso] anular:', xhr.status, xhr.responseText);
            var m = 'No se pudo anular el ingreso.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalIn({ title: 'No se pudo anular', text: m, icon: 'error' });
        });
    });
});
