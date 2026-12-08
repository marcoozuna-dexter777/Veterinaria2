/* =========================================================================
   INVENTARIOS - JS del modulo

   El circuito es: abrir -> bajar planilla -> contar en papel -> importar ->
   revisar y corregir -> cerrar.

   Igual que en Recepcion, el detalle NO es un DataTable: las filas vienen
   del inventario y no se agregan ni se sacan a mano (salvo por el boton
   "Agregar producto", que es un caso puntual). Es una tabla comun donde se
   escribe la cantidad contada.

   Las reglas de verdad -el teorico congelado, vacio distinto de cero, que la
   diferencia se aplique sin pisar lo que se movio en el medio, que un
   cerrado no se toque- estan en los procedimientos. Lo que se controla aca
   es para avisar antes del viaje, no para reemplazarlos.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_inventarios.php.
   ========================================================================= */

var URL_INV = '../../controladores/inventarios.php';

var CONFIG_LISTADO_INVENTARIOS = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_INV + '?op=listar',
    exportTitle: 'Inventarios',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass: 'inventario-link',
    linkDataAttr: 'numero_inventario'
};

/* El detalle que se esta mirando. Se guarda entero para poder filtrar y
   repintar sin volver a pedirlo al servidor. */
var INV_LINEAS  = [];
var INV_MOTIVOS = [];
var INV_MONEDA  = '';

/* Escapa para meter un valor dentro de un atributo value="". */
function attrInv(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

/* Texto seguro dentro de una celda. */
function txtInv(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

/* 1234567.5 -> "1.234.567,5" */
function numInv(v, dec) {
    if (v === null || v === undefined || v === '') { return '—'; }
    var n = Number(v);
    if (isNaN(n)) { return String(v); }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0, maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaInv(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISO() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0') + '-' + String(h.getDate()).padStart(2, '0');
}

function csrfInv() { return $('#inv_form input[name=csrf]').val(); }

/* SweetAlert colgado DENTRO del modal: el atrapa-foco de Bootstrap le roba
   el foco a todo lo que este fuera, y un prompt afuera no deja escribir. Es
   el mismo helper que usan Compras, Solicitud y Recepcion. */
function swalEnModalInv(opciones) {
    var modal = document.getElementById('modalinv');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return Swal.fire(conf);
}


/* =========================================================================
   LISTADO
   ========================================================================= */
$(document).ready(function () {

    /* Cualquier error de DataTables -JSON roto, columnas de menos- se avisa
       y el detalle va a la consola. Con errMode en 'none' se callaba y la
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

    initTablaDatos(CONFIG_LISTADO_INVENTARIOS);

    /* Los motivos de ajuste se piden una sola vez. */
    $.getJSON(URL_INV + '?op=motivos').done(function (d) {
        if (d && d.success) { INV_MOTIVOS = d.motivos || []; }
    }).fail(function () {
        console.error('[Inventarios] no se pudieron leer los motivos de ajuste');
    });
});

function recargarListadoInventarios() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_INVENTARIOS);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalinv', recargarListadoInventarios);


/* =========================================================================
   ABRIR EL MODAL
   ========================================================================= */

/* Nuevo inventario. */
$(document).on('click', '#btnnuevo', function () {
    INV_LINEAS = [];
    $('#codigo_inventario, #inv_estado').val('');
    $('#inv_ciego').val('1');
    $('#inv_titulo').text('Nuevo inventario');

    $('#inv_almacen').val('');
    $('#inv_fecha').val(hoyISO());
    $('#inv_observacion').val('');
    $('#inv_vence').val('');
    $('#inv_tipo').val('');
    $('#inv_marca').val('');
    $('#inv_ciego_chk').prop('checked', true);
    $('#inv_sin_saldo_chk').prop('checked', false);

    $('#inv_paso_abrir').show();
    $('#inv_paso_detalle').hide();
    $('#inv_caja_agregar').hide();

    $('#inv_btn_abrir').show();
    $('#inv_btn_guardar, #inv_btn_cerrar, #inv_btn_anular').hide();
    $('#inv_pie_ayuda').text('');

    $('#modalinv').modal('show');
});

/* Un inventario que ya existe. */
$(document).on('click', '#tabla_datos .inventario-link', function (e) {
    e.preventDefault();
    var numero = $.trim(String($(this).data('id') || ''));
    if (!numero || numero === 'undefined') { return; }
    abrirInventario(numero);
});

function abrirInventario(numero) {
    $.ajax({ url: URL_INV + '?op=buscar', type: 'POST', dataType: 'json',
             data: { numero_inventario: numero } })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Inventario', text: (d && d.error) || 'No se pudo abrir el inventario.', icon: 'error' });
            return;
        }
        pintarInventario(d);
        $('#modalinv').modal('show');
    })
    .fail(function (xhr) {
        console.error('[Inventarios] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Inventario', text: 'No se pudo abrir el inventario.', icon: 'error' });
    });
}


/* =========================================================================
   PINTAR
   ========================================================================= */
function pintarInventario(d) {
    INV_LINEAS = d.lineas || [];
    if (d.motivos && d.motivos.length) { INV_MOTIVOS = d.motivos; }
    INV_MONEDA = d.moneda_base || '';

    $('#codigo_inventario').val(d.codigo_inventario);
    $('#inv_numero').val(d.numero_inventario || '');
    $('#inv_estado').val(d.estado);
    $('#inv_ciego').val(d.ciego ? '1' : '0');
    $('#inv_titulo').text('Inventario ' + (d.numero_inventario || ''));

    $('#inv_paso_abrir').hide();
    $('#inv_paso_detalle').show();
    $('#inv_caja_agregar').hide();

    $('#inv_k_deposito').text(d.nombre_almacen || '—');
    $('#inv_k_fecha').text(fechaInv(d.fecha));
    $('#inv_k_estado').text(d.estado);
    $('.inv_moneda').text(INV_MONEDA || 'moneda base');

    pintarTotalesInv(d.totales || {});

    $('#inv_btn_planilla').attr('href', URL_INV + '?op=planilla&codigo_inventario=' + d.codigo_inventario);

    var cerrado = (d.estado === 'CERRADO' || d.estado === 'ANULADO');

    /* Un inventario cerrado o anulado es SOLO LECTURA: el kardex no se
       modifica, asi que dejar editar seria mentirle al usuario. */
    $('#inv_btn_abrir').hide();
    $('#inv_btn_guardar').toggle(!cerrado);
    $('#inv_btn_cerrar').toggle(d.estado === 'CONTADO');
    $('#inv_btn_anular').toggle(d.estado === 'ABIERTO' || d.estado === 'CONTADO');
    $('#inv_lbl_importar, #inv_btn_agregar').toggle(!cerrado);

    var $aviso = $('#inv_aviso_estado').hide().removeClass('alert-success alert-danger alert-warning alert-info');
    if (d.estado === 'CERRADO') {
        $aviso.addClass('alert-success').show().html(
            'Cerrado el <b>' + fechaInv(d.fecha_cierre, true) + '</b> por <b>' + txtInv(d.cerro || '—') + '</b>. ' +
            'Ya generó los ajustes en el kardex: no se puede modificar. Para corregir, hacé un inventario nuevo.');
    } else if (d.estado === 'ANULADO') {
        $aviso.addClass('alert-danger').show().html(
            'Este inventario está <b>ANULADO</b>: no generó ningún ajuste.');
    } else if (d.estado === 'ABIERTO') {
        $aviso.addClass('alert-info').show().html(
            'Está abierto y todavía no se cargó ningún conteo. Bajá la planilla, contá, y volvé a subirla.');
    } else {
        $aviso.addClass('alert-warning').show().html(
            'Hay conteo cargado. Revisá las diferencias y, cuando estés conforme, <b>cerralo</b>: ' +
            'ahí recién se mueve el stock.');
    }

    $('#inv_pie_ayuda').html(d.ciego && !cerrado
        ? 'Conteo <b>a ciegas</b>: la columna Sistema está tapada hasta que cierres.'
        : '');

    pintarDetalleInv();
}

function pintarTotalesInv(t) {
    $('#inv_k_contadas').text((t.contadas || 0) + ' / ' + (t.lineas || 0));
    $('#inv_k_faltante').text(numInv(t.valor_faltante, 0));
    $('#inv_k_sobrante').text(numInv(t.valor_sobrante, 0));
}

/* El combo de motivos de una linea. Se ofrecen solo los que sirven para el
   lado de la diferencia: un faltante no se explica con "sobrante de conteo". */
function comboMotivoInv(linea) {
    var dif = (linea.cantidad_contada === null || linea.cantidad_contada === undefined)
              ? null : Number(linea.cantidad_contada) - Number(linea.cantidad_sistema);

    if (dif === null || dif === 0) { return '<span class="text-muted">—</span>'; }

    var lado = dif > 0 ? 'ENTRADA' : 'SALIDA';
    var h = '<select class="form-select form-select-sm motivo" data-id="' +
            attrInv(linea.codigo_detalle_inventario) + '"><option value="">Sin motivo</option>';

    INV_MOTIVOS.forEach(function (m) {
        if (m.tipo !== 'AMBOS' && m.tipo !== lado) { return; }
        h += '<option value="' + attrInv(m.codigo_motivo) + '"' +
             (String(linea.codigo_motivo) === String(m.codigo_motivo) ? ' selected' : '') + '>' +
             txtInv(m.nombre_motivo) + '</option>';
    });
    return h + '</select>';
}

function pintarDetalleInv() {
    var $tb       = $('#tabla_inv_detalle tbody').empty();
    var soloDif   = $('#inv_solo_dif').is(':checked');
    var busca     = $.trim($('#inv_buscar').val()).toLowerCase();
    var cerrado   = ($('#inv_estado').val() === 'CERRADO' || $('#inv_estado').val() === 'ANULADO');
    var tapar     = ($('#inv_ciego').val() === '1') && !cerrado;
    var mostradas = 0;

    $('#th_sistema').text(tapar ? 'Sistema (oculto)' : 'Sistema');

    INV_LINEAS.forEach(function (l) {
        var contado = (l.cantidad_contada === null || l.cantidad_contada === undefined) ? null : Number(l.cantidad_contada);
        var dif     = contado === null ? null : contado - Number(l.cantidad_sistema);

        if (soloDif && (dif === null || dif === 0)) { return; }
        if (busca && String(l.nombre_producto || '').toLowerCase().indexOf(busca) === -1
                  && String(l.lote || '').toLowerCase().indexOf(busca) === -1) { return; }
        mostradas++;

        /* En un conteo ciego sin cerrar, la SITUACION tampoco se puede
           mostrar: el color de "FALTANTE" delata el teorico igual que el
           numero. Solo se dice si ya se conto o no. */
        var mostrarDif = !tapar || cerrado;
        var etiqueta   = mostrarDif ? (l.situacion || '')
                                    : (contado === null ? 'NO CONTADO' : 'CONTADO');
        var clase      = 'sit-' + String(etiqueta).replace(/ /g, '-');

        var $tr = $('<tr>', { 'data-id': l.codigo_detalle_inventario });
        if (Number(l.se_movio) === 1) { $tr.addClass('fila-movida'); }

        $tr.append('<td>' + txtInv(l.nombre_producto) +
                   (l.origen_linea === 'AGREGADO'
                    ? ' <span class="badge bg-secondary">agregado</span>' : '') + '</td>');
        $tr.append('<td>' + txtInv(l.lote || '—') + '</td>');
        $tr.append('<td>' + fechaInv(l.vencimiento) + '</td>');
        $tr.append('<td>' + txtInv(l.unidad || '—') + '</td>');

        /* En un conteo ciego sin cerrar, el teorico NO se muestra. */
        $tr.append(tapar
            ? '<td class="text-end tapado">oculto</td>'
            : '<td class="text-end">' + numInv(l.cantidad_sistema) + '</td>');

        $tr.append(cerrado
            ? '<td class="text-end fw-semibold">' + (contado === null ? '—' : numInv(contado)) + '</td>'
            : '<td class="text-end"><input type="number" class="form-control form-control-sm cant" min="0" step="any" ' +
              'data-id="' + attrInv(l.codigo_detalle_inventario) + '" value="' +
              (contado === null ? '' : attrInv(contado)) + '"></td>');

        /* La diferencia tampoco se adelanta en un conteo ciego: si el que
           carga ve "-3" al tipear, ya sabe cuanto decia el sistema. */
        $tr.append('<td class="text-end fw-semibold">' +
            (dif === null || !mostrarDif ? '—' : (dif > 0 ? '+' : '') + numInv(dif)) + '</td>');
        $tr.append('<td class="text-end">' +
            (dif === null || !mostrarDif ? '—' : numInv(l.valor_diferencia, 0)) + '</td>');

        $tr.append('<td><span class="badge ' + clase + '">' + txtInv(etiqueta) + '</span></td>');

        $tr.append('<td>' + (cerrado
            ? txtInv(l.nombre_motivo || '—')
            : comboMotivoInv(l)) + '</td>');

        $tr.append(cerrado
            ? '<td>' + txtInv(l.observacion || '') + '</td>'
            : '<td><input type="text" class="form-control form-control-sm obs" maxlength="255" ' +
              'data-id="' + attrInv(l.codigo_detalle_inventario) + '" value="' + attrInv(l.observacion || '') + '"></td>');

        $tb.append($tr);
    });

    if (mostradas === 0) {
        $tb.append('<tr><td colspan="11" class="text-muted">' +
            (INV_LINEAS.length ? 'Ningún renglón coincide con el filtro.' : 'El inventario no tiene líneas.') +
            '</td></tr>');
    }

    var conDif = INV_LINEAS.filter(function (l) {
        return l.cantidad_contada !== null && l.cantidad_contada !== undefined
            && Number(l.cantidad_contada) !== Number(l.cantidad_sistema); }).length;
    var movidas = INV_LINEAS.filter(function (l) { return Number(l.se_movio) === 1; }).length;

    $('#inv_pie_tabla').html(
        mostradas + ' de ' + INV_LINEAS.length + ' renglones · ' + conDif + ' con diferencia' +
        (movidas ? ' · <span class="text-warning-emphasis">' + movidas +
                   ' se movieron entre el conteo y el cierre (marcados con la barra naranja)</span>' : ''));
}

$(document).on('change', '#inv_solo_dif', pintarDetalleInv);
$(document).on('input', '#inv_buscar', pintarDetalleInv);

/* Lo que se escribe en la grilla se guarda en memoria al instante: asi
   filtrar o buscar no borra lo cargado. Al servidor recien va con Guardar. */
$(document).on('input', '#tabla_inv_detalle input.cant', function () {
    var id = String($(this).data('id'));
    var v  = $.trim($(this).val());
    INV_LINEAS.forEach(function (l) {
        if (String(l.codigo_detalle_inventario) !== id) { return; }
        /* VACIO NO ES CERO: vacio vuelve a "no contado". */
        l.cantidad_contada = (v === '') ? null : Number(v);
        l.situacion = (v === '') ? 'NO CONTADO'
            : (Number(v) === Number(l.cantidad_sistema) ? 'OK'
            : (Number(v) <  Number(l.cantidad_sistema) ? 'FALTANTE' : 'SOBRANTE'));
        l.valor_diferencia = (v === '') ? null
            : (Number(v) - Number(l.cantidad_sistema)) * Number(l.costo_unitario || 0);
    });
});

$(document).on('change', '#tabla_inv_detalle input.obs', function () {
    var id = String($(this).data('id')), v = $.trim($(this).val());
    INV_LINEAS.forEach(function (l) {
        if (String(l.codigo_detalle_inventario) === id) { l.observacion = v; }
    });
});

$(document).on('change', '#tabla_inv_detalle select.motivo', function () {
    var id = String($(this).data('id')), v = $(this).val();
    INV_LINEAS.forEach(function (l) {
        if (String(l.codigo_detalle_inventario) === id) { l.codigo_motivo = v === '' ? null : Number(v); }
    });
});


/* =========================================================================
   PASO 1: ABRIR
   ========================================================================= */
$(document).on('click', '#inv_btn_abrir', function () {
    var almacen = $('#inv_almacen').val();
    var fecha   = $('#inv_fecha').val();

    if (!almacen) { swalEnModalInv({ title: 'Falta el depósito', text: 'Elegí en qué depósito vas a contar.', icon: 'warning' }); return; }
    if (!fecha)   { swalEnModalInv({ title: 'Falta la fecha', text: 'Poné la fecha del conteo.', icon: 'warning' }); return; }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_INV + '?op=abrir', type: 'POST', dataType: 'json',
        data: {
            csrf: csrfInv(),
            codigo_almacen: almacen,
            fecha: fecha,
            observacion: $('#inv_observacion').val(),
            ciego: $('#inv_ciego_chk').is(':checked') ? '1' : '0',
            incluir_sin_saldo: $('#inv_sin_saldo_chk').is(':checked') ? '1' : '0',
            vence_en_dias: $.trim($('#inv_vence').val()),
            /* Vacio = sin filtro. El controlador los pasa por
               entero_o_null, asi que '' llega como NULL y AbrirInventario
               los ignora: no hace falta omitirlos. */
            codtip: $.trim($('#inv_tipo').val()),
            codigo_marca: $.trim($('#inv_marca').val())
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalInv({ title: 'No se pudo abrir', text: (d && d.error) || 'No se pudo abrir el inventario.', icon: 'error' });
            return;
        }
        swalEnModalInv({
            title: 'Inventario ' + d.numero_inventario,
            html: 'Se congelaron <b>' + d.lineas + '</b> renglones.<br>' +
                  'Ahora bajá la planilla, contá, y volvé a subirla.',
            icon: 'success'
        }).then(function () { abrirInventario(d.numero_inventario); });
    })
    .fail(function (xhr) {
        console.error('[Inventarios] abrir:', xhr.status, xhr.responseText);
        var m = 'No se pudo abrir el inventario.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalInv({ title: 'No se pudo abrir', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   IMPORTAR LA PLANILLA
   ========================================================================= */
$(document).on('change', '#inv_archivo', function () {
    var archivo = this.files && this.files[0];
    if (!archivo) { return; }

    var fd = new FormData();
    fd.append('csrf', csrfInv());
    fd.append('codigo_inventario', $('#codigo_inventario').val());
    fd.append('planilla', archivo);

    var $lbl = $('#inv_lbl_importar').addClass('disabled');
    var input = this;

    $.ajax({ url: URL_INV + '?op=importar', type: 'POST', data: fd,
             processData: false, contentType: false, dataType: 'json' })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalInv({ title: 'No se pudo importar', text: (d && d.error) || 'No se pudo leer la planilla.', icon: 'error' });
            return;
        }

        /* Lo que NO entro se muestra: descartarlo en silencio es como no
           haberlo importado, y el que sube la planilla no se entera. */
        var extra = '';
        if (d.sin_contar > 0) { extra += '<li>' + d.sin_contar + ' renglón(es) sin cantidad: quedaron <b>sin contar</b>.</li>'; }
        if (d.ajenas > 0)     { extra += '<li class="text-danger">' + d.ajenas + ' fila(s) no son de este inventario y se ignoraron.</li>'; }
        if (d.mal_numero > 0) { extra += '<li class="text-danger">' + d.mal_numero + ' cantidad(es) no son números y se ignoraron.</li>'; }

        swalEnModalInv({
            title: 'Planilla importada',
            html: 'Se tomaron <b>' + d.importadas + '</b> cantidades.' +
                  (d.con_diferencia !== null ? '<br>' + d.con_diferencia + ' renglón(es) con diferencia.' : '') +
                  (extra ? '<ul class="text-start small mt-2">' + extra + '</ul>' : ''),
            icon: (d.ajenas > 0 || d.mal_numero > 0) ? 'warning' : 'success'
        }).then(function () { refrescarDetalleInv(); });
    })
    .fail(function (xhr) {
        console.error('[Inventarios] importar:', xhr.status, xhr.responseText);
        var m = 'No se pudo importar la planilla.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalInv({ title: 'No se pudo importar', text: m, icon: 'error' });
    })
    .always(function () {
        $lbl.removeClass('disabled');
        /* Se limpia el input: sin esto, volver a elegir EL MISMO archivo no
           dispara el change y parece que el boton dejo de andar. */
        input.value = '';
    });
});

/* Vuelve a pedir el detalle sin cerrar el modal. El numero sale del campo
   escondido y no del titulo: si alguien cambia el texto del titulo, leerlo
   de ahi deja de funcionar sin que nada avise. */
function refrescarDetalleInv() {
    var numero = $.trim($('#inv_numero').val());
    if (!numero) { return; }
    $.ajax({ url: URL_INV + '?op=buscar', type: 'POST', dataType: 'json',
             data: { numero_inventario: numero } })
    .done(function (d) { if (d && !d.error) { pintarInventario(d); } });
}


/* =========================================================================
   AGREGAR UN PRODUCTO QUE APARECIO
   ========================================================================= */
$(document).on('click', '#inv_btn_agregar', function () {
    $('#inv_caja_agregar').toggle();
    $('#inv_ag_buscar, #inv_ag_producto, #inv_ag_lote, #inv_ag_venc, #inv_ag_cant').val('');
    $('#inv_ag_resultados').empty();
});

var temporizadorBusqueda = null;
$(document).on('input', '#inv_ag_buscar', function () {
    var texto = $.trim($(this).val());
    $('#inv_ag_producto').val('');
    clearTimeout(temporizadorBusqueda);

    if (texto.length < 2) { $('#inv_ag_resultados').empty(); return; }

    /* Se espera a que deje de tipear: sin esto sale una consulta por tecla. */
    temporizadorBusqueda = setTimeout(function () {
        $.getJSON(URL_INV + '?op=buscar_productos', { q: texto }).done(function (d) {
            var $r = $('#inv_ag_resultados').empty();
            if (!d || !d.success || !d.productos.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                return;
            }
            d.productos.forEach(function (p) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small ag-item" ' +
                    'data-id="' + attrInv(p.codigo_producto) + '" ' +
                    'data-lote="' + attrInv(p.requiere_lote) + '" ' +
                    'data-venc="' + attrInv(p.requiere_caducidad) + '">' +
                    txtInv(p.nombre) + ' <span class="text-muted">' + txtInv(p.nombre_unidad || '') + '</span></button>');
            });
        });
    }, 300);
});

$(document).on('click', '.ag-item', function () {
    $('#inv_ag_producto').val($(this).data('id'));
    $('#inv_ag_buscar').val($(this).text().trim());
    $('#inv_ag_resultados').empty();

    /* Si el producto lleva lote o vencimiento, se avisa antes de que el
       servidor lo rechace. */
    var pide = String($(this).data('lote')) === '1' || String($(this).data('venc')) === '1';
    $('#inv_ag_lote, #inv_ag_venc').toggleClass('border-warning', pide);
});

$(document).on('click', '#inv_ag_confirmar', function () {
    var prod = $('#inv_ag_producto').val();
    var cant = $.trim($('#inv_ag_cant').val());

    if (!prod) { swalEnModalInv({ title: 'Elegí un producto', text: 'Buscá el producto en la lista y tocalo.', icon: 'warning' }); return; }
    if (cant === '' || isNaN(Number(cant)) || Number(cant) < 0) {
        swalEnModalInv({ title: 'Falta la cantidad', text: 'Poné cuánto contaste de ese producto.', icon: 'warning' }); return;
    }

    guardarConteoInv([{
        codigo_producto:   prod,
        cantidad:          cant,
        numero_lote:       $.trim($('#inv_ag_lote').val()),
        fecha_vencimiento: $('#inv_ag_venc').val()
    }], 'Producto agregado al inventario.');
});


/* =========================================================================
   GUARDAR EL CONTEO
   ========================================================================= */
$(document).on('click', '#inv_btn_guardar', function () {
    var lineas = [];
    INV_LINEAS.forEach(function (l) {
        if (!l.codigo_detalle_inventario) { return; }
        lineas.push({
            codigo_detalle_inventario: l.codigo_detalle_inventario,
            cantidad:      (l.cantidad_contada === null || l.cantidad_contada === undefined) ? '' : l.cantidad_contada,
            codigo_motivo: l.codigo_motivo || '',
            observacion:   l.observacion || ''
        });
    });

    if (!lineas.length) { swalEnModalInv({ title: 'Nada para guardar', text: 'El inventario no tiene renglones.', icon: 'info' }); return; }
    guardarConteoInv(lineas, 'Conteo guardado. El stock todavía NO se movió: eso pasa al cerrar.');
});

function guardarConteoInv(lineas, mensajeOk) {
    var $b = $('#inv_btn_guardar').prop('disabled', true);

    $.ajax({
        url: URL_INV + '?op=guardar_detalle', type: 'POST', dataType: 'json',
        data: { csrf: csrfInv(), codigo_inventario: $('#codigo_inventario').val(), lineas: lineas }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalInv({ title: 'No se pudo guardar', text: (d && d.error) || 'No se pudo guardar el conteo.', icon: 'error' });
            return;
        }
        swalEnModalInv({ title: 'Listo', text: mensajeOk, icon: 'success', timer: 2200, showConfirmButton: false })
            .then(function () { refrescarDetalleInv(); });
    })
    .fail(function (xhr) {
        console.error('[Inventarios] guardar_detalle:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar el conteo.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalInv({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
}


/* =========================================================================
   CERRAR: el unico paso que mueve stock
   ========================================================================= */
$(document).on('click', '#inv_btn_cerrar', function () {

    var sinContar = INV_LINEAS.filter(function (l) {
        return l.cantidad_contada === null || l.cantidad_contada === undefined; }).length;
    var conDif = INV_LINEAS.filter(function (l) {
        return l.cantidad_contada !== null && l.cantidad_contada !== undefined
            && Number(l.cantidad_contada) !== Number(l.cantidad_sistema); }).length;

    var html = 'Se van a generar <b>' + conDif + '</b> ajuste(s) de stock.<br>' +
               '<span class="small text-muted">El ajuste es la diferencia que encontraste contando, ' +
               'aplicada sobre el saldo de hoy: lo que se vendió o recibió mientras contabas no se pisa.</span>';

    if (sinContar > 0) {
        html += '<hr><div class="text-start">Hay <b>' + sinContar + '</b> renglón(es) <b>sin contar</b>. ¿Qué hago con ellos?' +
                '<div class="form-check mt-2"><input class="form-check-input" type="radio" name="nc" id="nc_dejar" value="DEJAR" checked>' +
                '<label class="form-check-label" for="nc_dejar">Dejarlos como están <span class="text-muted small">(recomendado)</span></label></div>' +
                '<div class="form-check"><input class="form-check-input" type="radio" name="nc" id="nc_cero" value="CERO">' +
                '<label class="form-check-label" for="nc_cero">Tomarlos como cero ' +
                '<span class="text-danger small">— solo si contaste TODO el depósito</span></label></div></div>';
    }

    swalEnModalInv({
        title: '¿Cerrar el inventario?',
        html: html,
        icon: 'question',
        showCancelButton: true,
        confirmButtonText: 'Sí, cerrar y aplicar',
        cancelButtonText: 'No',
        confirmButtonColor: '#059669',
        preConfirm: function () {
            return { no_contadas: ($('#nc_cero').is(':checked') ? 'CERO' : 'DEJAR') };
        }
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        var $b = $('#inv_btn_cerrar').prop('disabled', true);

        $.ajax({
            url: URL_INV + '?op=cerrar', type: 'POST', dataType: 'json',
            data: { csrf: csrfInv(), codigo_inventario: $('#codigo_inventario').val(),
                    no_contadas: r.value.no_contadas }
        })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalInv({ title: 'No se pudo cerrar', text: (d && d.error) || 'No se pudo cerrar el inventario.', icon: 'error' });
                return;
            }
            swalEnModalInv({
                title: 'Inventario cerrado',
                html: 'Se aplicaron <b>' + d.ajustes + '</b> ajuste(s): ' +
                      d.entradas + ' de entrada y ' + d.salidas + ' de salida.<br>' +
                      '<span class="small text-muted">Ya están en el kardex de cada producto.</span>',
                icon: 'success'
            }).then(function () { refrescarDetalleInv(); });
        })
        .fail(function (xhr) {
            console.error('[Inventarios] cerrar:', xhr.status, xhr.responseText);
            var m = 'No se pudo cerrar el inventario. No se aplicó ningún ajuste.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalEnModalInv({ title: 'No se pudo cerrar', text: m, icon: 'error' });
        })
        .always(function () { $b.prop('disabled', false); });
    });
});


/* =========================================================================
   ANULAR
   ========================================================================= */
$(document).on('click', '#inv_btn_anular', function () {
    swalEnModalInv({
        title: '¿Anular el inventario?',
        text: 'Se descarta todo lo contado. No genera ningún ajuste y no se puede deshacer.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_INV + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfInv(), codigo_inventario: $('#codigo_inventario').val() } })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalInv({ title: 'No se pudo anular', text: (d && d.error) || 'No se pudo anular.', icon: 'error' });
                return;
            }
            swalEnModalInv({ title: 'Inventario anulado', icon: 'success', timer: 1800, showConfirmButton: false })
                .then(function () { $('#modalinv').modal('hide'); });
        })
        .fail(function (xhr) {
            console.error('[Inventarios] anular:', xhr.status, xhr.responseText);
            swalEnModalInv({ title: 'No se pudo anular', text: 'No se pudo anular el inventario.', icon: 'error' });
        });
    });
});


/* =========================================================================
   INFORME DE MOVIMIENTOS DEL PERIODO

   No es el inventario: es el kardex resumido por producto.
   ========================================================================= */
$(document).on('click', '#btnresumen', function () {
    if (!$('#res_desde').val()) {
        var d = new Date(); d.setMonth(d.getMonth() - 1);
        $('#res_desde').val(d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'));
    }
    if (!$('#res_hasta').val()) { $('#res_hasta').val(hoyISO()); }
    $('#modalresumen').modal('show');
    cargarResumen();
});

$(document).on('click', '#res_ver', cargarResumen);

function cargarResumen() {
    var $tb = $('#tabla_resumen tbody').html('<tr><td colspan="11" class="text-muted">Cargando…</td></tr>');

    $.getJSON(URL_INV + '?op=resumen', {
        codigo_almacen: $('#res_almacen').val(),
        desde: $('#res_desde').val(),
        hasta: $('#res_hasta').val()
    })
    .done(function (d) {
        $tb.empty();
        if (!d || !d.success) {
            $tb.append('<tr><td colspan="11" class="text-danger">' +
                txtInv((d && d.error) || 'No se pudo armar el informe.') + '</td></tr>');
            return;
        }
        if (!d.filas.length) {
            $tb.append('<tr><td colspan="11" class="text-muted">Sin movimientos en ese período.</td></tr>');
            return;
        }
        d.filas.forEach(function (f) {
            var entro = Number(f.compras) + Number(f.transferencias_entrada) + Number(f.ajustes_entrada);
            $tb.append('<tr>' +
                '<td>' + txtInv(f.producto) + '</td>' +
                '<td>' + txtInv(f.unidad || '—') + '</td>' +
                '<td class="text-end">' + numInv(f.saldo_inicial) + '</td>' +
                '<td class="text-end">' + numInv(entro) + '</td>' +
                '<td class="text-end">' + numInv(f.ventas) + '</td>' +
                '<td class="text-end">' + numInv(f.consumos) + '</td>' +
                '<td class="text-end">' + numInv(f.vencidos) + '</td>' +
                '<td class="text-end">' + numInv(f.rotos) + '</td>' +
                '<td class="text-end">' + numInv(f.otras_salidas) + '</td>' +
                '<td class="text-end fw-semibold">' + numInv(f.saldo_final) + '</td>' +
                '<td class="text-end">' + numInv(f.valor_final, 0) + '</td>' +
                '</tr>');
        });
    })
    .fail(function (xhr) {
        console.error('[Inventarios] resumen:', xhr.status, xhr.responseText);
        $tb.html('<tr><td colspan="11" class="text-danger">No se pudo armar el informe.</td></tr>');
    });
}
