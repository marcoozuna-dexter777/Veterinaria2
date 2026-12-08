/* =========================================================================
   PUNTO DE VENTA - JS

   Esta pantalla NO es un modal: es la pantalla del modulo. Se entra y ya se
   esta vendiendo. El listado de ventas registradas vive en listado.php.

   El flujo es el del mostrador: deposito -> cliente -> pasar productos por
   el lector -> COBRAR. Despues de guardar, la pantalla se limpia sola y
   queda lista para la venta siguiente; no hay que volver a entrar.

   LOS TOTALES QUE SE VEN ACA SON UN ESPEJO, NO LA VERDAD. Los calcula
   dbo.GuardarVenta en la base. Al servidor viajan producto, cantidad,
   precio y descuento: nunca los totales. Si el total viniera del navegador,
   cualquiera lo cambia desde el inspector.

   Necesita jQuery, Bootstrap, SweetAlert2 y el HTML de index.php +
   formulario_pos.php.
   ========================================================================= */

var URL_VEN = '../../controladores/ventas.php';
var URL_CLI = '../../controladores/clientes.php';

var LINEAS  = [];     // lo que se esta vendiendo
var PAGOS   = [];     // el reparto del cobro
var FORMAS  = [];     // el catalogo de formas de cobro
var MARCADA = -1;     // la linea marcada, para el boton de eliminar
var ULTIMOS = [];     // el ultimo resultado de la busqueda de productos

function attrPos(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtPos(v) {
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

function hoyISO() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

function csrfPos() { return $('#pos_csrf').val(); }

/* SweetAlert colgado DENTRO del modal que este abierto: el atrapa-foco de
   Bootstrap le roba el foco a todo lo que quede fuera. */
function swalPos(opciones, idModal) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById(idModal || '');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

/* Volver el foco al campo de codigo es lo que hace que la pantalla se pueda
   usar sin soltar el lector. Se llama despues de CADA cosa que agrega,
   quita o cambia algo. */
function focoCodigo() {
    setTimeout(function () {
        var $c = $('#pos_codigo');
        if (!$c.prop('disabled')) { $c.trigger('focus').trigger('select'); }
    }, 60);
}


/* =========================================================================
   ARRANQUE
   ========================================================================= */
$(document).ready(function () {
    $('#pos_fecha').val(hoyISO());
    pintarLineas();
    recalcular();

    $.getJSON(URL_VEN + '?op=arranque')
    .done(function (d) { if (d && d.success) { FORMAS = d.formas_cobro || []; } })
    .fail(function (xhr) { console.error('[POS] arranque:', xhr.status, xhr.responseText); });

    $('#pos_almacen').trigger('focus');
});


/* =========================================================================
   DEPOSITO

   Va primero porque de el salen el PRECIO -la lista de ese deposito- y el
   STOCK. Cambiarlo con productos ya cargados cambiaria los precios de lo
   que ya esta en pantalla, asi que se avisa y se vacia.
   ========================================================================= */
$(document).on('change', '#pos_almacen', function () {
    var alm = $(this).val();

    if (!alm) {
        $('#pos_codigo, #pos_btn_agregar').prop('disabled', true);
        $('#pos_lista_vigente').text('De él salen el precio y el stock.');
        return;
    }

    if (LINEAS.length) {
        Swal.fire({
            title: 'Cambiar de depósito',
            text: 'Los precios y el stock salen del depósito. Si lo cambiás, se vacía lo que ya cargaste.',
            icon: 'warning', showCancelButton: true,
            confirmButtonText: 'Cambiar y vaciar', cancelButtonText: 'Dejar como está'
        }).then(function (r) {
            if (r.isConfirmed) {
                LINEAS = []; MARCADA = -1;
                pintarLineas(); recalcular();
                habilitarCarga(alm);
            } else {
                $('#pos_almacen').val(ALMACEN_ANTERIOR);
            }
        });
        return;
    }

    habilitarCarga(alm);
});

/* Se guarda aparte para poder volver atras si el vendedor cancela el
   cambio: el <select> ya cambio de valor cuando llega el evento. */
var ALMACEN_ANTERIOR = '';
$(document).on('focus', '#pos_almacen', function () { ALMACEN_ANTERIOR = $(this).val(); });

function habilitarCarga(alm) {
    ALMACEN_ANTERIOR = alm;
    $('#pos_codigo, #pos_btn_agregar').prop('disabled', false);

    $.getJSON(URL_VEN + '?op=arranque', { codigo_almacen: alm })
    .done(function (d) {
        if (d && d.success) { FORMAS = d.formas_cobro || FORMAS; }
        /* Que lista se va a usar. Sirve para que el vendedor sepa con que
           precios esta trabajando ANTES de cobrar, y para darse cuenta de
           que este deposito todavia no tiene lista propia. */
        var lv = d && d.lista_vigente ? d.lista_vigente : null;
        $('#pos_lista_vigente').html(
            !lv ? '<span class="text-danger">No hay ninguna lista activa: el precio sale del costo más el margen.</span>'
                : 'Precios de: <b>' + txtPos(lv.nombre_lista) + '</b>' +
                  (lv.codigo_almacen === null ? ' <span class="text-muted">(lista general)</span>' : ''));
    })
    .fail(function () { $('#pos_lista_vigente').text('De él salen el precio y el stock.'); });

    focoCodigo();
}


/* =========================================================================
   CLIENTE
   ========================================================================= */
var tCli = null;

$(document).on('input', '#pos_cli_buscar', function () {
    var texto = $.trim($(this).val());
    clearTimeout(tCli);
    if (texto.length < 2) { $('#pos_cli_resultados').empty(); return; }

    /* Se espera a que deje de tipear: sin esto sale una consulta por tecla. */
    tCli = setTimeout(function () {
        $.getJSON(URL_CLI + '?op=buscar_texto', { q: texto })
        .done(function (d) {
            var $r = $('#pos_cli_resultados').empty();
            if (!d || !d.success || !d.clientes.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados. ' +
                          'Tocá <b>Nuevo</b> para cargarlo.</div>');
                return;
            }
            d.clientes.forEach(function (c) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small pos-cli" ' +
                    'data-id="' + attrPos(c.codclie) + '" data-nombre="' + attrPos(c.nomclie) + '">' +
                    txtPos(c.nomclie) +
                    '<span class="text-muted">' +
                      (c.documento ? ' · ' + txtPos(c.documento) : '') +
                      (c.telclie ? ' · ' + txtPos(c.telclie) : '') +
                      (Number(c.mascotas) ? ' · ' + c.mascotas + ' mascota(s)' : '') +
                    '</span></button>');
            });
        })
        .fail(function (xhr) { console.error('[POS] buscar cliente:', xhr.status, xhr.responseText); });
    }, 300);
});

$(document).on('click', '.pos-cli', function () {
    elegirCliente($(this).data('id'), $(this).data('nombre'));
});

function elegirCliente(codclie, nombre) {
    $('#pos_codclie').val(codclie);
    $('#pos_cliente_elegido').text(nombre);
    $('#pos_cli_buscar').val('');
    $('#pos_cli_resultados').empty();

    /* Las mascotas del cliente. Es opcional, pero si tiene una sola conviene
       dejarla puesta: es lo mas probable. */
    $.getJSON(URL_VEN + '?op=mascotas', { codclie: codclie })
    .done(function (d) {
        var $m = $('#pos_codmasc').empty().append('<option value="">— sin mascota —</option>');
        if (!d || !d.success || !d.mascotas.length) { $m.prop('disabled', true); return; }

        d.mascotas.forEach(function (x) {
            $m.append('<option value="' + attrPos(x.codmasc) + '">' + txtPos(x.nommasc) +
                      (x.nombre_especie ? ' (' + txtPos(x.nombre_especie) + ')' : '') + '</option>');
        });
        $m.prop('disabled', false);
        if (d.mascotas.length === 1) { $m.val(d.mascotas[0].codmasc); }
    });

    focoCodigo();
}

/* ---- alta rapida de cliente ---- */
$(document).on('click', '#pos_btn_cli_nuevo', function () {
    $('#cli_nomclie').val($.trim($('#pos_cli_buscar').val()));   // lo que ya escribio
    $('#cli_documento, #cli_telclie, #cli_mailclie, #cli_direclie').val('');
    $('#cli_codciu').val('');
    $('#modalclienuevo').modal('show');
    setTimeout(function () { $('#cli_nomclie').trigger('focus'); }, 300);
});

$(document).on('click', '#cli_btn_guardar', function () {
    var nombre = $.trim($('#cli_nomclie').val());
    if (nombre === '') {
        swalPos({ title: 'Falta el nombre', text: 'El cliente necesita un nombre.', icon: 'warning' },
                'modalclienuevo');
        $('#cli_nomclie').trigger('focus');
        return;
    }

    var $b = $(this).prop('disabled', true);

    /* Es el MISMO controlador que la pantalla de Clientes: no hay un alta de
       mostrador aparte que despues quede distinta. */
    $.ajax({
        url: URL_CLI + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:      csrfPos(),
            codclie:   '',
            nomclie:   nombre,
            documento: $.trim($('#cli_documento').val()),
            telclie:   $.trim($('#cli_telclie').val()),
            mailclie:  $.trim($('#cli_mailclie').val()),
            direclie:  $.trim($('#cli_direclie').val()),
            codciu:    $('#cli_codciu').val()
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalPos({ title: 'No se pudo guardar',
                      text: (d && d.error) || 'No se pudo guardar el cliente.', icon: 'error' },
                    'modalclienuevo');
            return;
        }
        $('#modalclienuevo').modal('hide');
        elegirCliente(d.codclie, d.nomclie || nombre);
        Swal.fire({ title: 'Cliente cargado', text: d.nomclie || nombre,
                    icon: 'success', timer: 1400, showConfirmButton: false });
    })
    .fail(function (xhr) {
        console.error('[POS] guardar cliente:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar el cliente.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalPos({ title: 'No se pudo guardar', text: m, icon: 'error' }, 'modalclienuevo');
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   PRODUCTOS

   El mismo campo sirve para el lector de codigo de barras y para escribir a
   mano. La diferencia la hace el Enter: el lector siempre manda Enter al
   final, y si lo que llego identifica a UN solo producto se agrega sin
   mostrar ninguna lista.
   ========================================================================= */
var tProd = null;

$(document).on('input', '#pos_codigo', function () {
    var texto = $.trim($(this).val());
    var alm   = $('#pos_almacen').val();
    clearTimeout(tProd);

    if (!alm || texto.length < 2) { $('#pos_resultados').empty(); ULTIMOS = []; return; }

    tProd = setTimeout(function () { buscarProductos(texto, false); }, 300);
});

/* Enter: no espera el debounce. Busca ya y, si hay un solo candidato, lo
   agrega. */
$(document).on('keydown', '#pos_codigo', function (e) {
    if (e.key !== 'Enter') { return; }
    e.preventDefault();
    clearTimeout(tProd);

    var texto = $.trim($(this).val());
    if (texto === '') { return; }
    buscarProductos(texto, true);
});

$(document).on('click', '#pos_btn_agregar', function () {
    var texto = $.trim($('#pos_codigo').val());
    if (texto === '') { focoCodigo(); return; }
    clearTimeout(tProd);
    buscarProductos(texto, true);
});

function buscarProductos(texto, agregarSiEsUno) {
    var alm = $('#pos_almacen').val();
    if (!alm) { return; }

    $.getJSON(URL_VEN + '?op=buscar_productos', { q: texto, codigo_almacen: alm })
    .done(function (d) {
        var $r = $('#pos_resultados').empty();

        if (!d || !d.success) {
            $r.append('<div class="list-group-item small text-danger">' +
                      txtPos((d && d.error) || 'No se pudo buscar.') + '</div>');
            return;
        }

        ULTIMOS = d.productos || [];

        if (!ULTIMOS.length) {
            $r.append('<div class="list-group-item small text-muted">Sin resultados para «' +
                      txtPos(texto) + '».</div>');
            return;
        }

        if (agregarSiEsUno) {
            /* Un codigo de barras o un codigo interno identifican a UNO. Se
               busca la coincidencia exacta antes de mirar cuantos resultados
               hubo: "500" puede traer 20 productos por el nombre y aun asi
               ser el codigo de barras exacto de uno. */
            var exacto = ULTIMOS.filter(function (p) {
                return String(p.codigo_barras || '') === texto
                    || String(p.codigo_producto) === texto;
            });

            if (exacto.length === 1) { agregarProducto(exacto[0]); return; }
            if (ULTIMOS.length === 1) { agregarProducto(ULTIMOS[0]); return; }
        }

        ULTIMOS.forEach(function (p, i) {
            var servicio  = Number(p.gestiona_stock) === 0;
            var sinStock  = !servicio && Number(p.stock) <= 0;
            var sinPrecio = p.precio === null || p.precio === undefined;

            $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small pos-prod' +
                (sinStock ? ' sin-stock-item' : (sinPrecio ? ' sin-precio-item' : '')) + '" ' +
                'data-i="' + i + '">' +
                '<div class="d-flex align-items-center">' +
                  '<span><b>' + txtPos(p.codigo_barras || p.codigo_producto) + '</b> · ' +
                  txtPos(p.nombre) + '</span>' +
                  '<span class="ms-auto">' +
                    (sinPrecio ? '<span class="text-danger">sin precio</span>' : '<b>' + gs(p.precio) + '</b>') +
                  '</span></div>' +
                '<div class="text-muted">' +
                  (servicio ? 'servicio' : ('stock: ' + num(p.stock))) +
                  ' · IVA ' + num(p.porcentaje_impuesto, 0) + '%' +
                  ' <span class="badge bg-light text-dark badge-origen">' + txtPos(p.origen_precio) + '</span>' +
                  (sinStock ? ' <span class="text-danger">— sin stock en este depósito</span>' : '') +
                '</div></button>');
        });
    })
    .fail(function (xhr) {
        console.error('[POS] buscar productos:', xhr.status, xhr.responseText);
        $('#pos_resultados').html('<div class="list-group-item small text-danger">' +
                                  'No se pudo buscar el producto.</div>');
    });
}

$(document).on('click', '.pos-prod', function () {
    var i = Number($(this).data('i'));
    if (isNaN(i) || !ULTIMOS[i]) { return; }
    agregarProducto(ULTIMOS[i]);
});

function agregarProducto(p) {
    $('#pos_codigo').val('');
    $('#pos_resultados').empty();

    var cant = Number($('#pos_cantidad').val());
    if (!cant || isNaN(cant) || cant <= 0) { cant = 1; }

    if (p.precio === null || p.precio === undefined) {
        Swal.fire({
            title: 'Ese producto no tiene precio',
            html: '<b>' + txtPos(p.nombre) + '</b> no tiene precio en ninguna lista y tampoco tiene ' +
                  'costo para calcularlo.<br><small>Se agrega en 0: escribí el precio en la línea, ' +
                  'o cargalo en Listas de Precio.</small>',
            icon: 'warning'
        });
        p.precio = 0;
    }

    /* Si ya esta en la venta se suma la cantidad en vez de agregar otra
       linea: la base tiene un unico por (venta, producto), y en el mostrador
       pasar dos veces el mismo articulo significa "dos". */
    var ya = -1;
    LINEAS.forEach(function (l, i) {
        if (String(l.codigo_producto) === String(p.codigo_producto)) { ya = i; }
    });

    if (ya >= 0) {
        LINEAS[ya].cantidad = Number(LINEAS[ya].cantidad) + cant;
        MARCADA = ya;
    } else {
        LINEAS.push({
            codigo_producto:     p.codigo_producto,
            codigo_barras:       p.codigo_barras,
            nombre:              p.nombre,
            unidad:              p.unidad,
            gestiona_stock:      Number(p.gestiona_stock),
            stock:               p.stock,
            porcentaje_impuesto: Number(p.porcentaje_impuesto) || 0,
            cantidad:            cant,
            precio_unitario:     Number(p.precio) || 0,
            descuento:           0
        });
        MARCADA = LINEAS.length - 1;
    }

    $('#pos_cantidad').val(1);
    pintarLineas();
    recalcular();
    focoCodigo();
}


/* =========================================================================
   LA TABLA
   ========================================================================= */
function pintarLineas() {
    var $tb = $('#tabla_lineas tbody').empty();

    if (!LINEAS.length) {
        $tb.append('<tr><td colspan="8" class="text-center text-muted py-4">' +
                   'Elegí el depósito y el cliente, y empezá a pasar productos.</td></tr>');
        $('#pos_btn_quitar').prop('disabled', true);
        return;
    }

    LINEAS.forEach(function (l, i) {
        var totalLinea = Number(l.cantidad) * Number(l.precio_unitario) - Number(l.descuento || 0);
        var pct = Number(l.porcentaje_impuesto) || 0;
        var iva = pct > 0 ? totalLinea * pct / (100 + pct) : 0;

        var faltaStock = l.gestiona_stock === 1 && l.stock !== null
                         && Number(l.cantidad) > Number(l.stock);

        var clases = (faltaStock ? 'sin-stock ' : '') + (i === MARCADA ? 'marcada' : '');
        var $tr = $('<tr>', { 'data-i': i, 'class': $.trim(clases) });

        $tr.append('<td class="text-muted">' + txtPos(l.codigo_barras || l.codigo_producto) + '</td>');

        $tr.append('<td>' + txtPos(l.nombre) +
            (l.gestiona_stock === 0 ? ' <span class="badge bg-info">servicio</span>' : '') +
            (l.unidad ? ' <span class="text-muted">· ' + txtPos(l.unidad) + '</span>' : '') +
            (faltaStock ? '<div class="text-danger" style="font-size:.75rem">Hay ' + num(l.stock) +
                          ' en este depósito: la venta no se va a poder guardar.</div>' : '') + '</td>');

        $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm cant" ' +
                   'min="0" step="any" value="' + attrPos(l.cantidad) + '"></td>');
        $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm precio" ' +
                   'min="0" step="any" value="' + attrPos(l.precio_unitario) + '"></td>');
        $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm desc" ' +
                   'min="0" step="any" value="' + attrPos(l.descuento || 0) + '"></td>');

        $tr.append('<td class="text-end">' + num(pct, 0) + '% <span class="text-muted">' + gs(iva) + '</span></td>');
        $tr.append('<td class="text-end fw-semibold">' + gs(totalLinea) + '</td>');
        $tr.append('<td><button type="button" class="btn btn-sm btn-link text-danger p-0 quitar" ' +
                   'title="Quitar">&times;</button></td>');

        $tb.append($tr);
    });

    $('#pos_btn_quitar').prop('disabled', MARCADA < 0 || !LINEAS[MARCADA]);
}

/* Marcar una fila es lo que habilita el boton de eliminar del panel de
   acciones. Se marca tocando en cualquier parte de la fila que no sea un
   campo: escribir en la cantidad no deberia cambiar la marca. */
$(document).on('click', '#tabla_lineas tbody tr', function (e) {
    if ($(e.target).is('input, button')) { return; }
    var i = Number($(this).data('i'));
    if (isNaN(i)) { return; }
    MARCADA = (MARCADA === i ? -1 : i);
    pintarLineas();
});

$(document).on('input', '#tabla_lineas input.cant, #tabla_lineas input.precio, #tabla_lineas input.desc',
function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !LINEAS[i]) { return; }

    LINEAS[i].cantidad        = Number($tr.find('.cant').val())   || 0;
    LINEAS[i].precio_unitario = Number($tr.find('.precio').val()) || 0;
    LINEAS[i].descuento       = Number($tr.find('.desc').val())   || 0;

    /* Se repinta solo ESTA fila y los totales. Repintar la tabla entera
       mientras se tipea le saca el foco al campo. */
    var totalLinea = LINEAS[i].cantidad * LINEAS[i].precio_unitario - LINEAS[i].descuento;
    var pct = Number(LINEAS[i].porcentaje_impuesto) || 0;
    var iva = pct > 0 ? totalLinea * pct / (100 + pct) : 0;

    $tr.find('td').eq(5).html(num(pct, 0) + '% <span class="text-muted">' + gs(iva) + '</span>');
    $tr.find('td').eq(6).text(gs(totalLinea));

    var faltaStock = LINEAS[i].gestiona_stock === 1 && LINEAS[i].stock !== null
                     && LINEAS[i].cantidad > Number(LINEAS[i].stock);
    $tr.toggleClass('sin-stock', faltaStock);

    recalcular();
});

$(document).on('click', '#tabla_lineas .quitar', function () {
    quitarLinea(Number($(this).closest('tr').data('i')));
});

$(document).on('click', '#pos_btn_quitar', function () { quitarLinea(MARCADA); });

function quitarLinea(i) {
    if (isNaN(i) || i < 0 || !LINEAS[i]) { return; }
    LINEAS.splice(i, 1);
    MARCADA = -1;
    pintarLineas();
    recalcular();
    focoCodigo();
}

$(document).on('click', '#pos_btn_vaciar', function () {
    if (!LINEAS.length) { return; }
    Swal.fire({
        title: 'Vaciar la venta', text: 'Se quitan los ' + LINEAS.length + ' producto(s) cargados.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Vaciar', cancelButtonText: 'No'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }
        LINEAS = []; MARCADA = -1;
        pintarLineas(); recalcular(); focoCodigo();
    });
});


/* =========================================================================
   TOTALES

   Espejo de lo que va a calcular la base. El precio es CON IVA incluido,
   asi que el impuesto se saca hacia atras: iva = total * pct / (100 + pct).
   ========================================================================= */
function totalesVenta() {
    var total = 0, iva = 0, exento = 0, desc = 0, items = 0;

    LINEAS.forEach(function (l) {
        var tl  = Number(l.cantidad) * Number(l.precio_unitario) - Number(l.descuento || 0);
        var pct = Number(l.porcentaje_impuesto) || 0;

        total += tl;
        desc  += Number(l.descuento || 0);
        items += Number(l.cantidad);
        if (pct > 0) { iva += tl * pct / (100 + pct); } else { exento += tl; }
    });

    /* Se redondea igual que el procedimiento, a 2 decimales, para que el
       espejo y la base digan el mismo numero. */
    return {
        total:  Math.round(total  * 100) / 100,
        iva:    Math.round(iva    * 100) / 100,
        exento: Math.round(exento * 100) / 100,
        desc:   Math.round(desc   * 100) / 100,
        items:  items
    };
}

function recalcular() {
    var t = totalesVenta();
    $('#pos_k_total').text(gs(t.total));
    $('#pos_k_items').text(num(t.items));
    $('#pos_k_iva').text(gs(t.iva));
    $('#pos_k_exento').text(gs(t.exento));
    $('#pos_k_desc').text(gs(t.desc));
}


/* =========================================================================
   COBRAR

   Las validaciones se hacen ANTES de abrir el modal: no tiene sentido
   pedirle al vendedor como se paga una venta que no se va a poder guardar.
   ========================================================================= */
$(document).on('click', '#pos_btn_cobrar', function () {

    var faltan = [];
    if (!$('#pos_almacen').val())          { faltan.push('el depósito'); }
    if (!$.trim($('#pos_codclie').val()))  { faltan.push('el cliente'); }
    if (!LINEAS.length)                    { faltan.push('al menos un producto'); }

    if (faltan.length) {
        Swal.fire({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var sinStock = LINEAS.filter(function (l) {
        return l.gestiona_stock === 1 && l.stock !== null && Number(l.cantidad) > Number(l.stock);
    });

    if (sinStock.length) {
        Swal.fire({
            title: 'No hay stock suficiente',
            html: 'Estos productos no tienen stock en el depósito elegido:<ul class="text-start small mt-2">' +
                  sinStock.map(function (l) {
                      return '<li><b>' + txtPos(l.nombre) + '</b>: pedís ' + num(l.cantidad) +
                             ' y hay ' + num(l.stock) + '</li>'; }).join('') +
                  '</ul><small>La base va a rechazar la venta igual.</small>',
            icon: 'error'
        });
        return;
    }

    var t = totalesVenta();
    $('#cob_total').text(gs(t.total));
    $('#cob_items').text(num(t.items));
    $('#cob_iva').text(gs(t.iva));
    $('#cob_exento').text(gs(t.exento));
    $('#cob_recibido').val('');
    $('#cob_vuelto').text('—');

    /* Se arranca de cero cada vez: un reparto que quedo de una venta
       anterior seria el peor error posible en esta pantalla. */
    PAGOS = [];
    pintarPagos();

    $('#modalcobro').modal('show');
    setTimeout(function () { $('#tabla_pagos .importe').first().trigger('focus').trigger('select'); }, 400);
});

function pintarPagos() {
    var $tb = $('#tabla_pagos tbody').empty();

    if (!PAGOS.length) {
        /* Arranca con una sola linea, en efectivo y por el total: es el caso
           de siempre y asi el vendedor no tiene que tocar nada. */
        var efectivo = FORMAS.length
            ? (FORMAS.filter(function (f) { return f.nombre_tipo_cobro === 'EFECTIVO'; })[0] || FORMAS[0])
            : null;
        PAGOS.push({
            codigo_tipo_cobro: efectivo ? efectivo.codigo_tipo_cobro : '',
            importe: totalesVenta().total,
            referencia: ''
        });
    }

    PAGOS.forEach(function (p, i) {
        var $tr = $('<tr>', { 'data-i': i });

        var op = '<select class="form-select form-select-sm forma">';
        FORMAS.forEach(function (f) {
            op += '<option value="' + attrPos(f.codigo_tipo_cobro) + '"' +
                  (String(p.codigo_tipo_cobro) === String(f.codigo_tipo_cobro) ? ' selected' : '') + '>' +
                  txtPos(f.nombre_tipo_cobro) + '</option>';
        });
        op += '</select>';

        $tr.append('<td>' + op + '</td>');
        $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm importe" ' +
                   'min="0" step="any" value="' + attrPos(p.importe) + '"></td>');
        $tr.append('<td><input type="text" class="form-control form-control-sm refer" maxlength="60" ' +
                   'placeholder="nº de transferencia, últimos 4…" value="' + attrPos(p.referencia || '') + '"></td>');
        $tr.append(PAGOS.length > 1
            ? '<td><button type="button" class="btn btn-sm btn-link text-danger p-0 quitar-pago">quitar</button></td>'
            : '<td></td>');

        $tb.append($tr);
    });

    estadoCobro();
}

$(document).on('click', '#cob_btn_agregar', function () {
    var t = totalesVenta().total;
    var pagado = PAGOS.reduce(function (a, p) { return a + (Number(p.importe) || 0); }, 0);
    PAGOS.push({
        codigo_tipo_cobro: FORMAS.length ? FORMAS[0].codigo_tipo_cobro : '',
        importe: Math.max(0, Math.round((t - pagado) * 100) / 100),
        referencia: ''
    });
    pintarPagos();
});

$(document).on('click', '#tabla_pagos .quitar-pago', function () {
    var i = Number($(this).closest('tr').data('i'));
    if (isNaN(i)) { return; }
    PAGOS.splice(i, 1);
    pintarPagos();
});

$(document).on('input change', '#tabla_pagos .forma, #tabla_pagos .importe, #tabla_pagos .refer', function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !PAGOS[i]) { return; }

    PAGOS[i].codigo_tipo_cobro = $tr.find('.forma').val();
    PAGOS[i].importe           = Number($tr.find('.importe').val()) || 0;
    PAGOS[i].referencia        = $tr.find('.refer').val();

    estadoCobro();
    calcularVuelto();
});

/* El faltante va a la ULTIMA linea: es la que el vendedor esta completando. */
$(document).on('click', '#cob_btn_completar', function () {
    if (!PAGOS.length) { return; }
    var t = totalesVenta().total;
    var otros = PAGOS.slice(0, -1).reduce(function (a, p) { return a + (Number(p.importe) || 0); }, 0);
    PAGOS[PAGOS.length - 1].importe = Math.max(0, Math.round((t - otros) * 100) / 100);
    pintarPagos();
    calcularVuelto();
});

function pagadoTotal() {
    return Math.round(PAGOS.reduce(function (a, p) { return a + (Number(p.importe) || 0); }, 0) * 100) / 100;
}

function estadoCobro() {
    var t = totalesVenta().total;
    var dif = Math.round((t - pagadoTotal()) * 100) / 100;
    var $e = $('#cob_estado').removeClass('falta sobra exacto');

    if (dif === 0)    { $e.addClass('exacto').text('Cobro completo: ' + gs(pagadoTotal())); }
    else if (dif > 0) { $e.addClass('falta').text('Faltan ' + gs(dif)); }
    else              { $e.addClass('sobra').text('Sobran ' + gs(-dif) + ' — la venta no se va a poder guardar'); }
}

/* El vuelto NO se guarda: es plata fisica. Lo que se registra es lo cobrado. */
function calcularVuelto() {
    var rec = Number($('#cob_recibido').val());
    var t   = totalesVenta().total;
    if (!rec || isNaN(rec) || !t) { $('#cob_vuelto').text('—'); return; }
    var v = Math.round((rec - t) * 100) / 100;
    $('#cob_vuelto').text(v >= 0 ? gs(v) : 'falta ' + gs(-v));
}

$(document).on('input', '#cob_recibido', calcularVuelto);


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#cob_btn_guardar', function () {

    var t = totalesVenta().total;
    var pagado = pagadoTotal();

    if (pagado !== t) {
        swalPos({
            title: 'El cobro no cuadra',
            html: 'Total <b>' + gs(t) + '</b>, cobrado <b>' + gs(pagado) + '</b>.<br>' +
                  (pagado < t ? 'Faltan ' + gs(t - pagado) : 'Sobran ' + gs(pagado - t)) +
                  '.<br><small>La venta se cobra entera: usá «Completar con el faltante» ' +
                  'o ajustá los importes.</small>',
            icon: 'warning'
        }, 'modalcobro');
        return;
    }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_VEN + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:           csrfPos(),
            codclie:        $('#pos_codclie').val(),
            codmasc:        $('#pos_codmasc').val(),
            codigo_almacen: $('#pos_almacen').val(),
            fecha:          $('#pos_fecha').val(),
            observacion:    $('#pos_observacion').val(),
            /* Al servidor van producto, cantidad, precio y descuento. Los
               totales NO: los calcula GuardarVenta. */
            lineas: LINEAS.map(function (l) {
                return {
                    codigo_producto: l.codigo_producto,
                    cantidad:        l.cantidad,
                    precio_unitario: l.precio_unitario,
                    descuento:       l.descuento || 0
                };
            }),
            pagos: PAGOS.map(function (p) {
                return {
                    codigo_tipo_cobro: p.codigo_tipo_cobro,
                    importe:           p.importe,
                    referencia:        p.referencia || ''
                };
            })
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalPos({ title: 'No se pudo guardar',
                      text: (d && d.error) || 'No se pudo registrar la venta.', icon: 'error' }, 'modalcobro');
            return;
        }

        var vuelto = $.trim($('#cob_recibido').val());
        var v = vuelto === '' ? null : Math.round((Number(vuelto) - t) * 100) / 100;

        $('#modalcobro').modal('hide');

        Swal.fire({
            title: 'Venta ' + d.numero_venta,
            html: 'Total cobrado: <b>' + gs(d.total) + '</b>' +
                  (v !== null && v > 0 ? '<br>Vuelto: <b>' + gs(v) + '</b>' : '') +
                  '<br><small>El stock ya se descargó.</small>',
            icon: 'success',
            confirmButtonText: 'Siguiente venta'
        }).then(nuevaVenta);
    })
    .fail(function (xhr) {
        console.error('[POS] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo registrar la venta.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalPos({ title: 'No se pudo guardar', text: m, icon: 'error' }, 'modalcobro');
    })
    .always(function () { $b.prop('disabled', false); });
});

/* Despues de cobrar, la pantalla queda lista para la venta siguiente. El
   DEPOSITO se mantiene: en el mostrador es siempre el mismo y volver a
   elegirlo en cada venta seria un clic de mas cien veces por dia. */
function nuevaVenta() {
    LINEAS = []; PAGOS = []; MARCADA = -1; ULTIMOS = [];

    $('#pos_codclie').val('');
    $('#pos_cliente_elegido').text('—');
    $('#pos_cli_buscar').val('');
    $('#pos_cli_resultados, #pos_resultados').empty();
    $('#pos_codmasc').empty().append('<option value="">—</option>').prop('disabled', true);
    $('#pos_observacion, #pos_codigo').val('');
    $('#pos_cantidad').val(1);
    $('#pos_fecha').val(hoyISO());

    pintarLineas();
    recalcular();
    $('#pos_cli_buscar').trigger('focus');
}

$(document).on('click', '#pos_btn_cancelar', function () {
    if (!LINEAS.length && !$.trim($('#pos_codclie').val())) { return; }

    Swal.fire({
        title: 'Cancelar la venta',
        text: 'Se borra todo lo cargado. Nada de esto se guardó todavía.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Cancelar la venta', cancelButtonText: 'Seguir vendiendo',
        confirmButtonColor: '#dc2626'
    }).then(function (r) { if (r.isConfirmed) { nuevaVenta(); } });
});
