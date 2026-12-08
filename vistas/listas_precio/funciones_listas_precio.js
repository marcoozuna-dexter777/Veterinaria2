/* =========================================================================
   LISTAS DE PRECIO - JS del modulo

   Una lista por deposito, mas una lista general. De aca sale el precio con
   el que vende el mostrador.

   La pantalla de precios es una PLANILLA: vienen todos los productos vivos,
   con precio y sin precio, y se completa. No hay que ir agregando producto
   por producto.

   Al guardar viajan SOLO las filas que el usuario toco. Mandar el catalogo
   entero en cada guardado es trabajo al vacio, y encima el procedimiento
   trata precio vacio o cero como "saca este producto de la lista": mandar
   todo haria que un producto sin tocar se interprete como una baja.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_listas_precio.php.
   ========================================================================= */

var URL_LP = '../../controladores/listas_precio.php';

var CONFIG_LISTADO_LP = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_LP + '?op=listar',
    exportTitle: 'Listas de precio',
    linkColumnIndex: 1,   // la 0 es la de seleccion; la 1 -el codigo- esta
                          // escondida, asi que Listar.js corre el enlace al
                          // nombre de la lista y saca el codigo de la 1.
    linkClass: 'lista-link',
    linkDataAttr: 'codigo_lista'
};

var LISTAS  = [];   // el catalogo de listas (para el combo de copiar)
var FILAS   = [];   // el detalle de la lista abierta
var TOCADAS = {};   // codigo_producto -> lo que se escribio, sin guardar aun

function attrLp(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtLp(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numLp(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function hoyISOLp() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

/* Lo que el usuario escribe puede venir con coma decimal, con punto de
   miles, o con las dos cosas. El servidor vuelve a validarlo: esto es solo
   para poder sumar y comparar en pantalla. */
function aNumeroLp(texto) {
    var s = $.trim(String(texto === undefined || texto === null ? '' : texto)).replace(/\s/g, '');
    if (s === '') { return null; }
    if (s.indexOf(',') !== -1 && s.indexOf('.') !== -1) { s = s.replace(/\./g, ''); }
    s = s.replace(',', '.');
    var n = Number(s);
    return isNaN(n) ? NaN : n;
}

function csrfLp() { return $('#lp_form input[name=csrf]').val(); }

/* SweetAlert colgado DENTRO del modal: el atrapa-foco de Bootstrap le roba
   el foco a todo lo que este fuera. */
function swalEnModalLp(opciones, idModal) {
    var modal = document.getElementById(idModal || 'modallp');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return Swal.fire(conf);
}

function avisoLp(html, clase) {
    $('#lp_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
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

    initTablaDatos(CONFIG_LISTADO_LP);
    cargarListas();
});

function recargarListadoLp() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_LP);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modallp', function () {
    recargarListadoLp();
    cargarListas();
});

function cargarListas() {
    $.getJSON(URL_LP + '?op=listas').done(function (d) {
        if (d && d.success) { LISTAS = d.listas || []; }
    }).fail(function (xhr) {
        console.error('[ListasPrecio] listas:', xhr.status, xhr.responseText);
    });
}


/* =========================================================================
   NUEVA LISTA
   ========================================================================= */
function limpiarLp() {
    FILAS = []; TOCADAS = {};

    $('#codigo_lista').val('');
    $('#nombre_lista, #lp_observacion, #lp_filtro').val('');
    $('#lp_almacen').val('');
    $('#vigencia_desde').val(hoyISOLp());
    $('#activa').prop('checked', true);
    $('#lp_solo_con_precio, #lp_solo_sin_precio').prop('checked', false);
    $('#tabla_precios tbody').empty();
    $('#lp_aviso').hide();
    $('#lp_bloque_precios').hide();
    $('#lp_btn_guardar_det, #lp_btn_eliminar').hide();
    $('#lp_form').find('input, select').not('[name=csrf]').prop('disabled', false);
    $('#lp_pista_cab').text('Guardá primero la lista y después se habilita la planilla de precios.');
}

$(document).on('click', '#btnnuevo', function () {
    limpiarLp();
    $('#lp_titulo').text('Nueva lista de precios');
    $('#modallp').modal('show');
    setTimeout(function () { $('#nombre_lista').trigger('focus'); }, 300);
});


/* =========================================================================
   ABRIR UNA LISTA
   ========================================================================= */
$(document).on('click', '#tabla_datos .lista-link', function (e) {
    e.preventDefault();
    var cod = $.trim(String($(this).data('id') || ''));
    if (!cod || cod === 'undefined') { return; }
    abrirLista(cod);
});

function abrirLista(codigo_lista) {
    /* La cabecera sale del catalogo que ya se trajo: es una consulta sola
       para todas las listas, no una por cada vez que se abre una. */
    var cab = null;
    for (var i = 0; i < LISTAS.length; i++) {
        if (String(LISTAS[i].codigo_lista) === String(codigo_lista)) { cab = LISTAS[i]; break; }
    }

    if (!cab) {
        /* El catalogo quedo viejo -alguien creo la lista desde otra pantalla-:
           se vuelve a traer y se reintenta una sola vez. */
        $.getJSON(URL_LP + '?op=listas').done(function (d) {
            if (!d || !d.success) { return; }
            LISTAS = d.listas || [];
            for (var j = 0; j < LISTAS.length; j++) {
                if (String(LISTAS[j].codigo_lista) === String(codigo_lista)) {
                    pintarCabeceraLp(LISTAS[j]);
                    $('#modallp').modal('show');
                    cargarDetalleLp();
                    return;
                }
            }
            Swal.fire({ title: 'Lista de precios', text: 'No se pudo abrir la lista.', icon: 'error' });
        });
        return;
    }

    pintarCabeceraLp(cab);
    $('#modallp').modal('show');
    cargarDetalleLp();
}

function pintarCabeceraLp(cab) {
    limpiarLp();

    $('#codigo_lista').val(cab.codigo_lista);
    $('#nombre_lista').val(cab.nombre_lista || '');
    $('#lp_almacen').val(cab.codigo_almacen === null ? '' : cab.codigo_almacen);
    $('#vigencia_desde').val(cab.vigencia_desde ? String(cab.vigencia_desde).substr(0, 10) : '');
    $('#activa').prop('checked', Number(cab.activa) === 1);
    $('#lp_observacion').val(cab.observacion || '');

    $('#lp_titulo').text('Lista: ' + (cab.nombre_lista || ''));
    $('#lp_pista_cab').html('Creada el ' + (cab.fecha_alta ? String(cab.fecha_alta).substr(0, 10) : '—')
        + (cab.creada_por ? ' por ' + txtLp(cab.creada_por) : '')
        + ' · ' + numLp(cab.productos, 0) + ' producto(s) con precio propio.');

    $('#lp_bloque_precios').show();
    $('#lp_btn_guardar_det, #lp_btn_eliminar').show();

    if (Number(cab.activa) !== 1) {
        avisoLp('Esta lista está <b>inactiva</b>: no se usa para vender. '
              + 'Sirve para prepararla y activarla cuando corresponda.', 'alert-warning');
    }
}


/* =========================================================================
   GUARDAR LA CABECERA
   ========================================================================= */
$(document).on('click', '#lp_btn_guardar_cab', function () {

    var nombre = $.trim($('#nombre_lista').val());
    if (nombre === '') {
        swalEnModalLp({ title: 'Falta el nombre', text: 'La lista necesita un nombre.', icon: 'warning' });
        $('#nombre_lista').trigger('focus');
        return;
    }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_LP + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:           csrfLp(),
            codigo_lista:   $('#codigo_lista').val(),
            nombre_lista:   nombre,
            codigo_almacen: $('#lp_almacen').val(),
            vigencia_desde: $('#vigencia_desde').val(),
            activa:         $('#activa').is(':checked') ? '1' : '0',
            observacion:    $.trim($('#lp_observacion').val())
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalLp({ title: 'No se pudo guardar',
                            text: (d && d.error) || 'No se pudo guardar la lista.', icon: 'error' });
            return;
        }

        var esNueva = !$.trim(String($('#codigo_lista').val()));
        $('#codigo_lista').val(d.codigo_lista);
        $('#lp_titulo').text('Lista: ' + (d.nombre_lista || nombre));
        $('#lp_bloque_precios').show();
        $('#lp_btn_guardar_det, #lp_btn_eliminar').show();
        avisoLp('Lista guardada. Ahora podés completar los precios.', 'alert-success');

        cargarListas();
        if (esNueva || !FILAS.length) { cargarDetalleLp(); }
    })
    .fail(function (xhr) {
        console.error('[ListasPrecio] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar la lista.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalLp({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   LA PLANILLA DE PRECIOS
   ========================================================================= */
function cargarDetalleLp() {
    var cl = $.trim(String($('#codigo_lista').val()));
    if (!cl) { return; }

    $('#tabla_precios tbody').html(
        '<tr><td colspan="9" class="text-center text-muted py-4">Cargando los productos…</td></tr>');

    $.getJSON(URL_LP + '?op=detalle', { codigo_lista: cl })
    .done(function (d) {
        if (!d || !d.success) {
            $('#tabla_precios tbody').html('<tr><td colspan="9" class="text-center text-danger py-4">'
                + txtLp((d && d.error) || 'No se pudo leer el detalle.') + '</td></tr>');
            return;
        }
        FILAS   = d.detalle || [];
        TOCADAS = {};
        pintarPlanilla();
    })
    .fail(function (xhr) {
        console.error('[ListasPrecio] detalle:', xhr.status, xhr.responseText);
        $('#tabla_precios tbody').html('<tr><td colspan="9" class="text-center text-danger py-4">'
            + 'No se pudo leer el detalle.</td></tr>');
    });
}

/* El precio sugerido: costo promedio mas el margen objetivo del producto.
   Es lo mismo que hace dbo.ObtenerPrecioVenta cuando no encuentra el
   producto en ninguna lista, asi que el sugerido de la pantalla y el precio
   de emergencia del servidor son el mismo numero. */
function sugeridoDe(f) {
    var costo  = Number(f.costo_promedio);
    var margen = Number(f.margen_objetivo);
    if (!costo || isNaN(costo) || costo <= 0) { return null; }
    if (isNaN(margen)) { margen = 0; }
    return Math.round(costo * (1 + margen / 100) * 100) / 100;
}

function pintarPlanilla() {
    if (!FILAS.length) {
        $('#tabla_precios tbody').html(
            '<tr><td colspan="9" class="text-center text-muted py-4">No hay productos activos.</td></tr>');
        actualizarKpisLp();
        return;
    }

    var html = '';
    for (var i = 0; i < FILAS.length; i++) {
        var f = FILAS[i];
        var sug = sugeridoDe(f);

        var propio   = (f.precio !== null && f.precio !== undefined && f.precio !== '');
        var heredado = (f.precio_heredado !== null && f.precio_heredado !== undefined && f.precio_heredado !== '');

        var hoy, claseHoy, estado;
        if (propio)        { hoy = numLp(f.precio);          claseHoy = 'propio';    estado = 'PROPIO'; }
        else if (heredado) { hoy = numLp(f.precio_heredado); claseHoy = 'heredado';  estado = 'HEREDADO'; }
        else               { hoy = 'sin precio';             claseHoy = 'sinprecio'; estado = 'SIN PRECIO'; }

        html += '<tr data-prod="' + attrLp(f.codigo_producto) + '"'
             +  ' data-busca="' + attrLp(String(f.nombre || '').toLowerCase() + ' '
                                       + String(f.codigo_barras || '').toLowerCase()) + '"'
             +  ' data-propio="' + (propio ? '1' : '0') + '">'
             +  '<td>' + txtLp(f.nombre) + '</td>'
             +  '<td class="text-muted">' + txtLp(f.codigo_barras || '—') + '</td>'
             +  '<td>' + txtLp(f.unidad || '—') + '</td>'
             +  '<td class="text-end">' + numLp(f.porcentaje_impuesto, 0) + '%</td>'
             +  '<td class="text-end">' + numLp(f.costo_promedio) + '</td>'
             +  '<td class="text-end">' + (sug === null ? '—' : numLp(sug)) + '</td>'
             +  '<td class="text-end ' + claseHoy + '">' + txtLp(hoy) + '</td>'
             +  '<td class="text-end"><input type="text" class="form-control form-control-sm precio"'
             +      ' value="' + attrLp(propio ? f.precio : '') + '"'
             +      ' data-sug="' + attrLp(sug === null ? '' : sug) + '"'
             +      ' placeholder="' + (sug === null ? '' : numLp(sug)) + '"></td>'
             +  '<td class="estado small text-muted">' + estado + '</td>'
             +  '</tr>';
    }

    $('#tabla_precios tbody').html(html);
    aplicarFiltroLp();
    actualizarKpisLp();
}

/* El filtro esconde filas en vez de volver a pintarlas: si se repintara, se
   perderia lo escrito en los precios que todavia no se guardaron. */
function aplicarFiltroLp() {
    var texto   = $.trim(String($('#lp_filtro').val() || '')).toLowerCase();
    var soloCon = $('#lp_solo_con_precio').is(':checked');
    var soloSin = $('#lp_solo_sin_precio').is(':checked');

    $('#tabla_precios tbody tr').each(function () {
        var $tr = $(this);
        if ($tr.data('prod') === undefined) { return; }

        var ok = true;
        if (texto !== '' && String($tr.data('busca')).indexOf(texto) === -1) { ok = false; }

        var tienePropio = String($tr.data('propio')) === '1';
        if (soloCon && !tienePropio) { ok = false; }
        if (soloSin &&  tienePropio) { ok = false; }

        $tr.toggle(ok);
    });
}

$(document).on('input', '#lp_filtro', aplicarFiltroLp);
$(document).on('change', '#lp_solo_con_precio', function () {
    if ($(this).is(':checked')) { $('#lp_solo_sin_precio').prop('checked', false); }
    aplicarFiltroLp();
});
$(document).on('change', '#lp_solo_sin_precio', function () {
    if ($(this).is(':checked')) { $('#lp_solo_con_precio').prop('checked', false); }
    aplicarFiltroLp();
});

/* Cada tecla marca la fila. No se repinta nada mas que el estado de ESA
   fila: repintar la tabla mientras se escribe le saca el foco al input. */
$(document).on('input', '#tabla_precios input.precio', function () {
    var $inp = $(this);
    var $tr  = $inp.closest('tr');
    var prod = $tr.data('prod');
    if (prod === undefined) { return; }

    var crudo = $.trim(String($inp.val()));
    var n     = aNumeroLp(crudo);

    if (crudo !== '' && (isNaN(n) || n < 0)) {
        $inp.addClass('is-invalid');
        $tr.find('.estado').text('REVISAR');
        return;
    }
    $inp.removeClass('is-invalid');

    TOCADAS[String(prod)] = crudo;
    $tr.addClass('tocada');
    $tr.find('.estado').text(crudo === '' || n === 0 ? 'SE SACA DE LA LISTA' : 'SIN GUARDAR');

    actualizarKpisLp();
});

function actualizarKpisLp() {
    var propio = 0, sin = 0;
    for (var i = 0; i < FILAS.length; i++) {
        var f = FILAS[i];
        var tienePropio = (f.precio !== null && f.precio !== undefined && f.precio !== '');
        var tieneHered  = (f.precio_heredado !== null && f.precio_heredado !== undefined && f.precio_heredado !== '');
        if (tienePropio) { propio++; }
        else if (!tieneHered) { sin++; }
    }
    $('#lp_k_prod').text(numLp(FILAS.length, 0));
    $('#lp_k_propio').text(numLp(propio, 0));
    $('#lp_k_sin').text(numLp(sin, 0));
    $('#lp_k_toca').text(numLp(Object.keys(TOCADAS).length, 0));
}

/* "Poner el sugerido a los vacios que se ven": actua solo sobre las filas
   visibles y solo sobre las que estan vacias. Asi el filtro es lo que
   delimita el alcance, y no hay forma de pisar sin querer un precio que ya
   estaba puesto. */
$(document).on('click', '#lp_btn_sugerir', function () {
    var tocadas = 0;

    $('#tabla_precios tbody tr:visible').each(function () {
        var $tr  = $(this);
        var $inp = $tr.find('input.precio');
        if (!$inp.length) { return; }
        if ($.trim(String($inp.val())) !== '') { return; }

        var sug = $.trim(String($inp.data('sug')));
        if (sug === '') { return; }

        $inp.val(sug).trigger('input');
        tocadas++;
    });

    if (!tocadas) {
        swalEnModalLp({ title: 'Nada para completar',
                        text: 'De lo que se ve, no hay precios vacíos con un sugerido disponible '
                            + '(el sugerido sale del costo promedio, y sin compras cargadas no hay costo).',
                        icon: 'info' });
        return;
    }
    avisoLp('Se completaron <b>' + numLp(tocadas, 0) + '</b> precio(s) con el sugerido. '
          + 'Revisalos y tocá <b>Guardar los precios</b>.', 'alert-warning');
});


/* =========================================================================
   GUARDAR LOS PRECIOS
   ========================================================================= */
$(document).on('click', '#lp_btn_guardar_det', function () {

    var cl = $.trim(String($('#codigo_lista').val()));
    if (!cl) {
        swalEnModalLp({ title: 'Guardá primero la lista',
                        text: 'Todavía no existe la lista donde poner los precios.', icon: 'warning' });
        return;
    }

    if ($('#tabla_precios input.precio.is-invalid').length) {
        swalEnModalLp({ title: 'Hay precios mal escritos',
                        text: 'Revisá las filas marcadas: hay un precio que no es un número o es negativo.',
                        icon: 'warning' });
        return;
    }

    var claves = Object.keys(TOCADAS);
    if (!claves.length) {
        swalEnModalLp({ title: 'No cambiaste nada',
                        text: 'No hay ningún precio nuevo para guardar.', icon: 'info' });
        return;
    }

    var lineas = [], saca = 0;
    for (var i = 0; i < claves.length; i++) {
        var crudo = TOCADAS[claves[i]];
        var n = aNumeroLp(crudo);
        if (crudo === '' || n === null || n === 0) { saca++; }
        lineas.push({ codigo_producto: claves[i], precio: (crudo === '' ? '0' : crudo) });
    }

    var texto = 'Se van a guardar ' + numLp(lineas.length, 0) + ' precio(s).';
    if (saca) {
        texto += ' De esos, ' + numLp(saca, 0) + ' quedan vacíos o en cero, así que esos productos '
               + 'SALEN de esta lista y vuelven a cobrarse con la lista general o con el costo más margen.';
    }

    var $b = $(this);

    swalEnModalLp({ title: 'Guardar los precios', text: texto, icon: 'question',
                    showCancelButton: true, confirmButtonText: 'Guardar',
                    cancelButtonText: 'Cancelar' })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $b.prop('disabled', true);

        $.ajax({
            url: URL_LP + '?op=guardar_detalle', type: 'POST', dataType: 'json',
            data: { csrf: csrfLp(), codigo_lista: cl, lineas: lineas }
        })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalLp({ title: 'No se pudo guardar',
                                text: (d && d.error) || 'No se pudieron guardar los precios.', icon: 'error' });
                return;
            }
            avisoLp('Precios guardados. La lista tiene <b>' + numLp(d.con_precio, 0)
                  + '</b> producto(s) con precio propio.', 'alert-success');
            cargarListas();
            cargarDetalleLp();   // vuelve a traer los heredados, que pudieron cambiar
        })
        .fail(function (xhr) {
            console.error('[ListasPrecio] guardar_detalle:', xhr.status, xhr.responseText);
            var m = 'No se pudieron guardar los precios.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalEnModalLp({ title: 'No se pudo guardar', text: m, icon: 'error' });
        })
        .always(function () { $b.prop('disabled', false); });
    });
});


/* =========================================================================
   COPIAR DE OTRA LISTA
   ========================================================================= */
$(document).on('click', '#lp_btn_copiar', function () {
    var cl = $.trim(String($('#codigo_lista').val()));
    if (!cl) { return; }

    var html = '<option value="">Elegí la lista de origen…</option>';
    for (var i = 0; i < LISTAS.length; i++) {
        if (String(LISTAS[i].codigo_lista) === cl) { continue; }   // a si misma no
        html += '<option value="' + attrLp(LISTAS[i].codigo_lista) + '">'
             +  txtLp(LISTAS[i].nombre_lista
                      + (LISTAS[i].nombre_almacen ? ' (' + LISTAS[i].nombre_almacen + ')' : ' (general)')
                      + ' · ' + LISTAS[i].productos + ' producto(s)')
             +  '</option>';
    }

    $('#cop_desde').html(html);
    $('#cop_ajuste').val(0);
    $('#cop_pisar').prop('checked', false);
    $('#cop_aviso').hide();
    $('#modalcopiar').modal('show');
});

$(document).on('click', '#cop_btn', function () {

    var desde = $.trim(String($('#cop_desde').val() || ''));
    if (desde === '') {
        swalEnModalLp({ title: 'Falta el origen', text: 'Elegí de qué lista copiar.', icon: 'warning' },
                      'modalcopiar');
        return;
    }

    var ajuste = aNumeroLp($('#cop_ajuste').val());
    if (ajuste === null) { ajuste = 0; }
    if (isNaN(ajuste)) {
        swalEnModalLp({ title: 'Ajuste inválido', text: 'El ajuste tiene que ser un número.', icon: 'warning' },
                      'modalcopiar');
        return;
    }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_LP + '?op=copiar', type: 'POST', dataType: 'json',
        data: {
            csrf:        csrfLp(),
            desde_lista: desde,
            hacia_lista: $('#codigo_lista').val(),
            ajuste_pct:  String(ajuste),
            pisar:       $('#cop_pisar').is(':checked') ? '1' : '0'
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalLp({ title: 'No se pudo copiar',
                            text: (d && d.error) || 'No se pudo copiar la lista.', icon: 'error' },
                          'modalcopiar');
            return;
        }
        $('#modalcopiar').modal('hide');
        avisoLp('Precios copiados. La lista tiene <b>' + numLp(d.con_precio, 0)
              + '</b> producto(s) con precio propio.', 'alert-success');
        cargarListas();
        cargarDetalleLp();
    })
    .fail(function (xhr) {
        console.error('[ListasPrecio] copiar:', xhr.status, xhr.responseText);
        var m = 'No se pudo copiar la lista.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalLp({ title: 'No se pudo copiar', text: m, icon: 'error' }, 'modalcopiar');
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   DAR DE BAJA LA LISTA

   Baja logica. El procedimiento la rechaza si alguna venta la uso: los
   precios con los que se vendio tienen que seguir siendo consultables.
   ========================================================================= */
$(document).on('click', '#lp_btn_eliminar', function () {
    var cl = $.trim(String($('#codigo_lista').val()));
    if (!cl) { return; }

    swalEnModalLp({
        title: 'Dar de baja la lista',
        text: 'La lista deja de estar disponible. Si alguna venta la usó, no se puede dar de baja.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Dar de baja', cancelButtonText: 'Cancelar',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_LP + '?op=eliminar', type: 'POST', dataType: 'json',
                 data: { csrf: csrfLp(), codigo_lista: cl } })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalLp({ title: 'No se pudo dar de baja',
                                text: (d && d.error) || 'No se pudo dar de baja la lista.', icon: 'error' });
                return;
            }
            $('#modallp').modal('hide');
            Swal.fire({ title: 'Lista dada de baja', icon: 'success', timer: 1600, showConfirmButton: false });
        })
        .fail(function (xhr) {
            console.error('[ListasPrecio] eliminar:', xhr.status, xhr.responseText);
            var m = 'No se pudo dar de baja la lista.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalEnModalLp({ title: 'No se pudo dar de baja', text: m, icon: 'error' });
        });
    });
});
