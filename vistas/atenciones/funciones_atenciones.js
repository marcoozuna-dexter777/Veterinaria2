/* =========================================================================
   HISTORIA CLINICA - JS del modulo

   Una atencion es una visita. Alrededor cuelgan dos cosas: el CONSUMO
   INTERNO -lo que se uso y sale del deposito- y las APLICACIONES -vacunas
   y desparasitaciones, con su proxima fecha-.

   EL CONSUMO SALE DEL STOCK DENTRO DE LA MISMA TRANSACCION QUE LA
   ATENCION. Si una ampolla no puede salir, no se guarda la atencion
   tampoco: una historia clinica que dice que se aplico algo que nunca
   salio del deposito es peor que no tener historia.

   Una atencion guardada se puede CORREGIR EN EL TEXTO, pero no se le puede
   agregar consumo ni aplicaciones: eso obligaria a deshacer movimientos de
   stock ya hechos. Si esta mal, se anula.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_atenciones.php.
   ========================================================================= */

var URL_AT = '../../controladores/atenciones.php';

var CONFIG_LISTADO_AT = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_AT + '?op=listar',
    exportTitle: 'Atenciones',
    linkColumnIndex: 1,   // la 0 es la de seleccion; la 1 es el Nº
    linkClass: 'atencion-link',
    linkDataAttr: 'numero_atencion'
};

var CONSUMO  = [];
var APLICADO = [];
var VETS_A   = [];
var TIPOS_A  = [];
var ULT_PROD = [];
var SOLO_LECTURA = false;

function attrAt(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtAt(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numAt(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaAt(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function hoyISOAt() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}
function horaAhora() {
    var h = new Date();
    return String(h.getHours()).padStart(2, '0') + ':' + String(h.getMinutes()).padStart(2, '0');
}

/* Suma dias sin pasar por la zona horaria: con new Date('2026-09-27') el
   navegador la interpreta como UTC y en Paraguay puede devolver el dia
   anterior. */
function sumarDiasAt(iso, dias) {
    var p = String(iso).split('-');
    var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    d.setDate(d.getDate() + Number(dias));
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0')
                           + '-' + String(d.getDate()).padStart(2, '0');
}

/* Meses a algo que se lee: "3 años 2 meses". */
function edad(meses) {
    if (meses === null || meses === undefined) { return '—'; }
    var a = Math.floor(Number(meses) / 12), m = Number(meses) % 12;
    if (a <= 0) { return m + ' mes(es)'; }
    return a + ' año(s)' + (m ? ' ' + m + ' mes(es)' : '');
}

function csrfAt() { return $('#at_form input[name=csrf]').val(); }

function swalAt(opciones, idModal) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById(idModal || 'modalat');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

function avisoAt(html, clase) {
    $('#at_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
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

    initTablaDatos(CONFIG_LISTADO_AT);

    $.getJSON(URL_AT + '?op=arranque')
    .done(function (d) {
        if (!d || !d.success) { return; }
        VETS_A  = d.veterinarios || [];
        TIPOS_A = d.tipos || [];

        var v = '<option value="">—</option>';
        VETS_A.forEach(function (x) {
            v += '<option value="' + attrAt(x.codusu) + '">' + txtAt(x.nomusu) + '</option>';
        });
        $('#at_vet').html(v);

        /* La agenda manda aca con ?turno=&codmasc= cuando se toca
           "atender": la atencion se abre con el turno ya enganchado. */
        abrirDesdeLaAgenda();
    })
    .fail(function (xhr) { console.error('[Atenciones] arranque:', xhr.status, xhr.responseText); });
});

function recargarListadoAt() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_AT);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalat', recargarListadoAt);

function abrirDesdeLaAgenda() {
    var p = new URLSearchParams(window.location.search);
    var turno = p.get('turno'), codmasc = p.get('codmasc');
    if (!turno || !codmasc) { return; }

    nuevaAtencion();
    $('#at_codigo_turno').val(turno);
    elegirMascotaAt(codmasc, null);
    avisoAt('Esta atención viene del <b>turno ' + txtAt(turno) + '</b>. ' +
            'Al guardarla, el turno queda como atendido.', 'alert-info');
    $('#modalat').modal('show');
}


/* =========================================================================
   NUEVA ATENCION
   ========================================================================= */
function nuevaAtencion() {
    CONSUMO = []; APLICADO = []; ULT_PROD = []; SOLO_LECTURA = false;

    $('#codigo_atencion, #at_numero, #at_codigo_turno, #at_codmasc').val('');
    $('#at_masc_buscar, #at_motivo, #at_anamnesis, #at_diagnostico, #at_tratamiento').val('');
    $('#at_indicaciones, #at_observacion, #at_peso, #at_temp, #at_proximo').val('');
    $('#at_masc_resultados, #at_prod_resultados').empty();
    $('#at_ficha').hide().empty();
    $('#at_vet, #at_almacen').val('');
    $('#at_fecha').val(hoyISOAt());
    $('#at_hora').val(horaAhora());
    $('#at_aviso').hide();
    $('#at_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', false);
    $('#at_prod_buscar').prop('disabled', true);
    $('#at_btn_anular').hide();
    /* Se vuelve a mostrar: al mirar una atencion guardada queda escondido,
       y sin esto seguia escondido en la siguiente atencion nueva. */
    $('#at_btn_aplicacion').show();
    $('#at_btn_guardar').show().text('Guardar la atención');
    $('#at_titulo').text('Nueva atención');
    pintarConsumo();
    pintarAplicado();
}

$(document).on('click', '#btnnuevo', function () {
    nuevaAtencion();
    $('#modalat').modal('show');
    setTimeout(function () { $('#at_masc_buscar').trigger('focus'); }, 300);
});


/* =========================================================================
   LA MASCOTA
   ========================================================================= */
function buscadorMascotas(idInput, idResultados, alElegir) {
    var t = null;

    $(document).on('input', idInput, function () {
        var texto = $.trim($(this).val());
        clearTimeout(t);
        if (texto.length < 2) { $(idResultados).empty(); return; }

        /* Se espera a que deje de tipear: sin esto sale una consulta por
           tecla. */
        t = setTimeout(function () {
            $.getJSON(URL_AT + '?op=mascotas', { q: texto })
            .done(function (d) {
                var $r = $(idResultados).empty();
                if (!d || !d.success || !d.mascotas.length) {
                    $r.append('<div class="list-group-item small text-muted">Sin resultados. ' +
                              'Si es nueva, cargala primero en Mascotas.</div>');
                    return;
                }
                d.mascotas.forEach(function (m) {
                    $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small masc-op" ' +
                        'data-id="' + attrAt(m.codmasc) + '" data-nombre="' + attrAt(m.nommasc) + '">' +
                        '<b>' + txtAt(m.nommasc) + '</b>' +
                        '<span class="text-muted">' +
                          (m.nombre_especie ? ' · ' + txtAt(m.nombre_especie) : '') +
                          (m.nombre_raza ? ' ' + txtAt(m.nombre_raza) : '') +
                          (m.nomclie ? ' · ' + txtAt(m.nomclie) : '') +
                          (m.telclie ? ' · ' + txtAt(m.telclie) : '') +
                        '</span>' +
                        (Number(m.atrasadas) > 0
                            ? '<span class="float-end txt-atrasada">' + m.atrasadas + ' vacuna(s) atrasada(s)</span>'
                            : '') +
                        (Number(m.fallecida) === 1
                            ? '<span class="float-end text-muted">fallecida</span>' : '') +
                        '</button>');
                });
            })
            .fail(function (xhr) { console.error('[Atenciones] mascotas:', xhr.status, xhr.responseText); });
        }, 300);
    });

    $(document).on('click', idResultados + ' .masc-op', function () {
        alElegir($(this).data('id'), $(this).data('nombre'));
    });
}

buscadorMascotas('#at_masc_buscar', '#at_masc_resultados', function (id, nombre) {
    elegirMascotaAt(id, nombre);
});

buscadorMascotas('#hist_masc_buscar', '#hist_masc_resultados', function (id) {
    cargarHistoria(id);
});

function elegirMascotaAt(codmasc, nombre) {
    $('#at_codmasc').val(codmasc);
    $('#at_masc_buscar').val(nombre || '');
    $('#at_masc_resultados').empty();

    /* La ficha y lo que tiene atrasado, arriba de todo: es lo que el
       veterinario necesita ANTES de tocar al animal. */
    $.getJSON(URL_AT + '?op=historia', { codmasc: codmasc })
    .done(function (d) {
        if (!d || !d.success || !d.ficha) { return; }
        var f = d.ficha;

        $('#at_masc_buscar').val(f.nommasc);
        $('#at_ficha').show().html(fichaHtml(f, d.aplicaciones || []));

        /* El peso anterior se propone: casi siempre cambia poco y tenerlo
           puesto hace que nadie lo deje vacio. */
        if (f.peso_actual && !$.trim($('#at_peso').val())) {
            $('#at_peso').val(f.peso_actual);
        }

        var atrasadas = (d.aplicaciones || []).filter(function (a) { return a.situacion === 'ATRASADA'; });
        if (atrasadas.length) {
            avisoAt('<b>' + txtAt(f.nommasc) + '</b> tiene ' + atrasadas.length +
                    ' aplicación(es) atrasada(s): ' +
                    atrasadas.map(function (a) { return txtAt(a.nombre_tipo_aplicacion); }).join(', ') +
                    '. Aprovechá que está acá.', 'alert-warning');
        }
    });
}

function fichaHtml(f, aplicaciones) {
    var atrasadas = (aplicaciones || []).filter(function (a) { return a.situacion === 'ATRASADA'; }).length;

    return '<div class="dato"><small>Mascota</small><b>' + txtAt(f.nommasc) + '</b></div>' +
           '<div class="dato"><small>Especie / raza</small>' +
             txtAt(f.nombre_especie || '—') + ' ' + txtAt(f.nombre_raza || '') + '</div>' +
           '<div class="dato"><small>Sexo</small>' + txtAt(f.sexo || '—') +
             (Number(f.castrado) === 1 ? ' · castrado' : '') + '</div>' +
           '<div class="dato"><small>Edad</small>' + edad(f.edad_meses) + '</div>' +
           '<div class="dato"><small>Último peso</small>' +
             (f.peso_actual ? numAt(f.peso_actual, 3) + ' kg' : '—') + '</div>' +
           '<div class="dato"><small>Dueño</small>' + txtAt(f.nomclie || '—') +
             (f.telclie ? ' · ' + txtAt(f.telclie) : '') + '</div>' +
           '<div class="dato"><small>Atenciones</small>' + numAt(f.total_atenciones, 0) +
             (f.ultima_atencion ? ' · última ' + fechaAt(f.ultima_atencion) : '') + '</div>' +
           (Number(f.fallecida) === 1
              ? '<div class="dato txt-atrasada"><small>Estado</small>FALLECIDA ' +
                (f.fecha_fallecimiento ? fechaAt(f.fecha_fallecimiento) : '') + '</div>' : '') +
           (atrasadas ? '<div class="dato txt-atrasada"><small>Atrasadas</small>' +
                        atrasadas + ' aplicación(es)</div>' : '');
}


/* =========================================================================
   CONSUMO INTERNO
   ========================================================================= */
$(document).on('change', '#at_almacen', function () {
    var alm = $(this).val();
    $('#at_prod_buscar').prop('disabled', !alm || SOLO_LECTURA);

    /* Cambiar de deposito con productos cargados: el stock que se mostro
       era el del otro deposito, asi que lo cargado ya no significa lo
       mismo. */
    if (alm && CONSUMO.length) {
        avisoAt('Cambiaste de depósito. Revisá las cantidades: el stock que se mostró ' +
                'era el del depósito anterior.', 'alert-warning');
    }
});

var tProdAt = null;

$(document).on('input', '#at_prod_buscar', function () {
    var texto = $.trim($(this).val());
    var alm   = $('#at_almacen').val();
    clearTimeout(tProdAt);

    if (!alm || texto.length < 2) { $('#at_prod_resultados').empty(); ULT_PROD = []; return; }

    tProdAt = setTimeout(function () {
        $.getJSON(URL_AT + '?op=productos', { q: texto, codigo_almacen: alm })
        .done(function (d) {
            var $r = $('#at_prod_resultados').empty();

            if (!d || !d.success) {
                $r.append('<div class="list-group-item small text-danger">' +
                          txtAt((d && d.error) || 'No se pudo buscar.') + '</div>');
                return;
            }

            ULT_PROD = d.productos || [];

            if (!ULT_PROD.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                return;
            }

            ULT_PROD.forEach(function (p, i) {
                var servicio = Number(p.gestiona_stock) === 0;
                var sin = !servicio && Number(p.stock) <= 0;
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small at-prod' +
                    (sin ? ' fila-atrasada' : '') + '" data-i="' + i + '">' +
                    txtAt(p.nombre) +
                    '<span class="float-end text-muted">' +
                      (servicio ? 'servicio: no lleva stock'
                                : 'hay ' + numAt(p.stock) + (sin ? ' — sin stock' : '')) +
                    '</span></button>');
            });
        });
    }, 300);
});

$(document).on('click', '.at-prod', function () {
    var i = Number($(this).data('i'));
    if (isNaN(i) || !ULT_PROD[i]) { return; }
    var p = ULT_PROD[i];

    $('#at_prod_buscar').val('');
    $('#at_prod_resultados').empty();

    /* Si ya esta, se suma: la base tiene un unico por (atencion, producto). */
    var ya = -1;
    CONSUMO.forEach(function (c, j) {
        if (String(c.codigo_producto) === String(p.codigo_producto)) { ya = j; }
    });

    if (ya >= 0) {
        CONSUMO[ya].cantidad = Number(CONSUMO[ya].cantidad) + 1;
    } else {
        CONSUMO.push({
            codigo_producto: p.codigo_producto,
            nombre:          p.nombre,
            unidad:          p.unidad,
            gestiona_stock:  Number(p.gestiona_stock),
            stock:           p.stock,
            cantidad:        1,
            observacion:     ''
        });
    }

    pintarConsumo();
    setTimeout(function () { $('#at_prod_buscar').trigger('focus'); }, 60);
});

function pintarConsumo() {
    var $tb = $('#tabla_at_consumo tbody').empty();

    if (!CONSUMO.length) {
        $tb.append('<tr><td colspan="6" class="text-muted">No se usó nada del depósito.</td></tr>');
        $('#at_pie_consumo').text('No se usó nada del depósito.');
        return;
    }

    CONSUMO.forEach(function (c, i) {
        var falta = c.gestiona_stock === 1 && c.stock !== null && Number(c.cantidad) > Number(c.stock);

        var $tr = $('<tr>', { 'data-i': i, 'class': falta ? 'fila-atrasada' : '' });

        $tr.append('<td>' + txtAt(c.nombre) +
            (c.gestiona_stock === 0 ? ' <span class="badge bg-info">servicio</span>' : '') +
            (falta ? '<div class="txt-atrasada" style="font-size:.75rem">Hay ' + numAt(c.stock) +
                     ': la atención no se va a poder guardar.</div>' : '') + '</td>');
        $tr.append('<td>' + txtAt(c.unidad || '—') + '</td>');

        if (SOLO_LECTURA) {
            $tr.append('<td class="text-end">' + numAt(c.cantidad) + '</td>');
            $tr.append('<td class="text-end">—</td>');
            $tr.append('<td>' + txtAt(c.observacion || '—') + '</td>');
            $tr.append('<td></td>');
        } else {
            $tr.append('<td class="text-end"><input type="number" class="form-control form-control-sm cant" ' +
                       'min="0" step="any" value="' + attrAt(c.cantidad) + '"></td>');
            $tr.append('<td class="text-end text-muted">' +
                       (c.gestiona_stock === 0 ? '—' : numAt(c.stock)) + '</td>');
            $tr.append('<td><input type="text" class="form-control form-control-sm obs" maxlength="255" ' +
                       'value="' + attrAt(c.observacion) + '"></td>');
            $tr.append('<td><button type="button" class="btn btn-sm btn-link text-danger p-0 quitar-cons" ' +
                       'title="Quitar">&times;</button></td>');
        }

        $tb.append($tr);
    });

    $('#at_pie_consumo').html(CONSUMO.length + ' producto(s). Sale del depósito al guardar, ' +
        'dentro de la <b>misma transacción</b>: si algo no puede salir, no se guarda nada.');
}

/* Se repinta solo la fila tocada: repintar la tabla entera mientras se
   tipea le saca el foco al campo. */
$(document).on('input', '#tabla_at_consumo input.cant, #tabla_at_consumo input.obs', function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !CONSUMO[i]) { return; }

    CONSUMO[i].cantidad    = Number($tr.find('.cant').val()) || 0;
    CONSUMO[i].observacion = $tr.find('.obs').val();

    var falta = CONSUMO[i].gestiona_stock === 1 && CONSUMO[i].stock !== null
                && CONSUMO[i].cantidad > Number(CONSUMO[i].stock);
    $tr.toggleClass('fila-atrasada', falta);
});

$(document).on('click', '#tabla_at_consumo .quitar-cons', function () {
    var i = Number($(this).closest('tr').data('i'));
    if (isNaN(i)) { return; }
    CONSUMO.splice(i, 1);
    pintarConsumo();
});


/* =========================================================================
   APLICACIONES
   ========================================================================= */
$(document).on('click', '#at_btn_aplicacion', function () {
    if (!TIPOS_A.length) {
        swalAt({ title: 'No hay tipos cargados',
                 text: 'El catálogo de vacunas y desparasitaciones está vacío.', icon: 'warning' });
        return;
    }
    APLICADO.push({
        codigo_tipo_aplicacion: TIPOS_A[0].codigo_tipo_aplicacion,
        proxima_fecha: proximaDe(TIPOS_A[0]),
        numero_lote: '',
        observacion: ''
    });
    pintarAplicado();
});

function proximaDe(tipo) {
    if (!tipo || tipo.dias_proxima === null || tipo.dias_proxima === undefined) { return ''; }
    return sumarDiasAt($('#at_fecha').val() || hoyISOAt(), tipo.dias_proxima);
}

function pintarAplicado() {
    var $tb = $('#tabla_at_aplic tbody').empty();

    if (!APLICADO.length) {
        $tb.append('<tr><td colspan="5" class="text-muted">No se aplicó nada.</td></tr>');
        $('#at_pie_aplic').text('No se aplicó nada.');
        return;
    }

    APLICADO.forEach(function (a, i) {
        var $tr = $('<tr>', { 'data-i': i });

        if (SOLO_LECTURA) {
            $tr.append('<td>' + txtAt(a.nombre_tipo_aplicacion || '') + '</td>');
            $tr.append('<td>' + fechaAt(a.proxima_fecha) + '</td>');
            $tr.append('<td>' + txtAt(a.numero_lote || '—') + '</td>');
            $tr.append('<td>' + txtAt(a.observacion || '—') + '</td>');
            $tr.append('<td></td>');
        } else {
            var op = '<select class="form-select form-select-sm tipo">';
            TIPOS_A.forEach(function (t) {
                op += '<option value="' + attrAt(t.codigo_tipo_aplicacion) + '"' +
                      (String(a.codigo_tipo_aplicacion) === String(t.codigo_tipo_aplicacion) ? ' selected' : '') +
                      '>' + txtAt(t.nombre_tipo_aplicacion) + '</option>';
            });
            op += '</select>';

            $tr.append('<td>' + op + '</td>');
            $tr.append('<td><input type="date" class="form-control form-control-sm prox" value="' +
                       attrAt(a.proxima_fecha) + '"></td>');
            $tr.append('<td><input type="text" class="form-control form-control-sm lote" maxlength="50" ' +
                       'placeholder="lote" value="' + attrAt(a.numero_lote) + '"></td>');
            $tr.append('<td><input type="text" class="form-control form-control-sm obsap" maxlength="255" ' +
                       'value="' + attrAt(a.observacion) + '"></td>');
            $tr.append('<td><button type="button" class="btn btn-sm btn-link text-danger p-0 quitar-ap" ' +
                       'title="Quitar">&times;</button></td>');
        }

        $tb.append($tr);
    });

    $('#at_pie_aplic').html(APLICADO.length + ' aplicación(es). La próxima fecha queda ' +
        '<b>congelada</b>: si mañana cambia el intervalo del catálogo, esto conserva la fecha ' +
        'con la que se le dijo al dueño que volviera.');
}

$(document).on('change', '#tabla_at_aplic select.tipo', function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !APLICADO[i]) { return; }

    var elegido = $(this).val();
    APLICADO[i].codigo_tipo_aplicacion = elegido;

    /* El valor se guarda antes de filtrar: adentro del callback `this` ya
       no es el <select>, y atarlo con bind() era pedir un error futuro. */
    var tipo = TIPOS_A.filter(function (t) {
        return String(t.codigo_tipo_aplicacion) === String(elegido);
    })[0];

    APLICADO[i].proxima_fecha = proximaDe(tipo);
    $tr.find('.prox').val(APLICADO[i].proxima_fecha);
});

$(document).on('input', '#tabla_at_aplic input', function () {
    var $tr = $(this).closest('tr');
    var i = Number($tr.data('i'));
    if (isNaN(i) || !APLICADO[i]) { return; }

    APLICADO[i].proxima_fecha = $tr.find('.prox').val();
    APLICADO[i].numero_lote   = $tr.find('.lote').val();
    APLICADO[i].observacion   = $tr.find('.obsap').val();
});

$(document).on('click', '#tabla_at_aplic .quitar-ap', function () {
    var i = Number($(this).closest('tr').data('i'));
    if (isNaN(i)) { return; }
    APLICADO.splice(i, 1);
    pintarAplicado();
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#at_btn_guardar', function () {

    if (!$.trim($('#at_codmasc').val())) {
        swalAt({ title: 'Falta la mascota', text: 'Elegí a quién se está atendiendo.', icon: 'warning' });
        return;
    }

    if (CONSUMO.length && !$('#at_almacen').val()) {
        swalAt({ title: 'Falta el depósito',
                 text: 'Para descontar lo que se usó hace falta decir de qué depósito sale.',
                 icon: 'warning' });
        return;
    }

    var sinStock = CONSUMO.filter(function (c) {
        return c.gestiona_stock === 1 && c.stock !== null && Number(c.cantidad) > Number(c.stock);
    });

    if (sinStock.length) {
        swalAt({
            title: 'No hay stock suficiente',
            html: 'Estos productos no alcanzan en el depósito elegido:<ul class="text-start small mt-2">' +
                  sinStock.map(function (c) {
                      return '<li><b>' + txtAt(c.nombre) + '</b>: usás ' + numAt(c.cantidad) +
                             ' y hay ' + numAt(c.stock) + '</li>'; }).join('') +
                  '</ul><small>La base va a rechazar la atención igual.</small>',
            icon: 'error'
        });
        return;
    }

    var editando = !!$.trim($('#codigo_atencion').val());

    if (editando && (CONSUMO.length || APLICADO.length)) {
        /* La base lo rechaza igual; se avisa antes para no hacerle perder
           el viaje. */
        swalAt({
            title: 'No se puede agregar a una atención guardada',
            html: 'El texto se puede corregir, pero el consumo y las aplicaciones no: ' +
                  'habría que deshacer movimientos de stock ya hechos.<br>' +
                  '<small>Si está mal, anulá la atención y cargala de nuevo.</small>',
            icon: 'warning'
        });
        return;
    }

    var $b = $(this).prop('disabled', true);
    var fecha = $('#at_fecha').val() + 'T' + ($('#at_hora').val() || '00:00');

    $.ajax({
        url: URL_AT + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:               csrfAt(),
            codigo_atencion:    $('#codigo_atencion').val(),
            codmasc:            $('#at_codmasc').val(),
            codusu_veterinario: $('#at_vet').val(),
            codigo_almacen:     $('#at_almacen').val(),
            codigo_turno:       $('#at_codigo_turno').val(),
            fecha:              fecha,
            motivo:             $.trim($('#at_motivo').val()),
            anamnesis:          $.trim($('#at_anamnesis').val()),
            peso:               $('#at_peso').val(),
            temperatura:        $('#at_temp').val(),
            diagnostico:        $.trim($('#at_diagnostico').val()),
            tratamiento:        $.trim($('#at_tratamiento').val()),
            indicaciones:       $.trim($('#at_indicaciones').val()),
            proximo_control:    $('#at_proximo').val(),
            observacion:        $.trim($('#at_observacion').val()),
            consumo: CONSUMO.map(function (c) {
                return { codigo_producto: c.codigo_producto, cantidad: c.cantidad,
                         observacion: c.observacion || '' };
            }),
            aplicaciones: APLICADO.map(function (a) {
                return { codigo_tipo_aplicacion: a.codigo_tipo_aplicacion,
                         proxima_fecha: a.proxima_fecha || '',
                         numero_lote: a.numero_lote || '',
                         observacion: a.observacion || '' };
            })
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalAt({ title: 'No se pudo guardar',
                     text: (d && d.error) || 'No se pudo guardar la atención.', icon: 'error' });
            return;
        }
        swalAt({
            title: 'Atención ' + (d.numero_atencion || '') + ' guardada',
            html: (d.consumo ? d.consumo + ' producto(s) salieron del depósito.<br>' : '') +
                  (d.aplicaciones ? d.aplicaciones + ' aplicación(es) registradas.' : ''),
            icon: 'success'
        }).then(function () { abrirAtencion(d.numero_atencion); });
    })
    .fail(function (xhr) {
        console.error('[Atenciones] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar la atención.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalAt({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   ABRIR UNA ATENCION
   ========================================================================= */
$(document).on('click', '#tabla_datos .atencion-link', function (e) {
    e.preventDefault();
    var n = $.trim(String($(this).data('id') || ''));
    if (!n || n === 'undefined') { return; }
    abrirAtencion(n);
});

function abrirAtencion(numero) {
    $.getJSON(URL_AT + '?op=buscar', { numero_atencion: numero })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Atención', text: (d && d.error) || 'No se pudo abrir.', icon: 'error' });
            return;
        }
        pintarAtencion(d);
        $('#modalat').modal('show');
    })
    .fail(function (xhr) {
        console.error('[Atenciones] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Atención', text: 'No se pudo abrir la atención.', icon: 'error' });
    });
}

function pintarAtencion(d) {
    nuevaAtencion();

    $('#codigo_atencion').val(d.codigo_atencion);
    $('#at_numero').val(d.numero_atencion);
    $('#at_titulo').text('Atención ' + (d.numero_atencion || '') + ' — ' + (d.nommasc || ''));

    $('#at_codmasc').val(d.codmasc);
    $('#at_masc_buscar').val(d.nommasc || '');
    $('#at_vet').val(d.codusu_veterinario || '');
    $('#at_almacen').val(d.codigo_almacen || '');

    var f = String(d.fecha || '');
    $('#at_fecha').val(f.substr(0, 10));
    $('#at_hora').val(f.substr(11, 5));

    $('#at_motivo').val(d.motivo || '');
    $('#at_anamnesis').val(d.anamnesis || '');
    $('#at_peso').val(d.peso || '');
    $('#at_temp').val(d.temperatura || '');
    $('#at_diagnostico').val(d.diagnostico || '');
    $('#at_tratamiento').val(d.tratamiento || '');
    $('#at_indicaciones').val(d.indicaciones || '');
    $('#at_proximo').val(d.proximo_control ? String(d.proximo_control).substr(0, 10) : '');
    $('#at_observacion').val(d.observacion || '');

    CONSUMO = (d.consumo || []).map(function (c) {
        return {
            codigo_producto: c.codigo_producto, nombre: c.nombre_producto, unidad: c.unidad,
            gestiona_stock: Number(c.gestiona_stock), stock: null,
            cantidad: Number(c.cantidad), observacion: c.observacion || ''
        };
    });

    APLICADO = (d.aplicaciones || []).filter(function (a) { return Number(a.anulada) === 0; });

    SOLO_LECTURA = Number(d.anulada) === 1;

    /* El texto se puede corregir; el consumo y las aplicaciones no. */
    $('#at_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', SOLO_LECTURA);
    $('#at_prod_buscar').prop('disabled', true);
    $('#at_btn_aplicacion').toggle(false);
    $('#at_btn_guardar').toggle(!SOLO_LECTURA).text('Guardar las correcciones');
    $('#at_btn_anular').toggle(!SOLO_LECTURA);

    if (SOLO_LECTURA) {
        avisoAt('Esta atención está <b>ANULADA</b> desde el ' + fechaAt(d.fecha_baja, true) +
                (d.anulo ? ' por ' + txtAt(d.anulo) : '') +
                (d.motivo_anulacion ? '.<br>Motivo: ' + txtAt(d.motivo_anulacion) : '.') +
                '<br>Lo que se había usado volvió al depósito.', 'alert-danger');
    } else {
        avisoAt('El <b>texto</b> se puede corregir. El consumo y las aplicaciones no: ' +
                'habría que deshacer movimientos de stock ya hechos. Si está mal, anulala.', 'alert-info');
    }

    /* La ficha de la mascota arriba, como en una atencion nueva. */
    $.getJSON(URL_AT + '?op=historia', { codmasc: d.codmasc })
    .done(function (h) {
        if (h && h.success && h.ficha) { $('#at_ficha').show().html(fichaHtml(h.ficha, h.aplicaciones || [])); }
    });

    pintarConsumo();
    pintarAplicado();
}


/* =========================================================================
   ANULAR

   El consumo vuelve al deposito leyendo los movimientos originales, y las
   aplicaciones de esa atencion se dan de baja: si la consulta no existio,
   la vacuna tampoco.
   ========================================================================= */
$(document).on('click', '#at_btn_anular', function () {
    var ca = $.trim($('#codigo_atencion').val());
    if (!ca) { return; }

    swalAt({
        title: '¿Anular la atención?',
        html: 'Lo que se usó vuelve al depósito y las vacunas que se anotaron en esta consulta ' +
              'se dan de baja.<br><small>No se puede deshacer.</small>',
        input: 'text', inputLabel: 'Motivo (opcional)',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_AT + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfAt(), codigo_atencion: ca, motivo: r.value || '' } })
        .done(function (d) {
            if (!d || !d.success) {
                swalAt({ title: 'No se pudo anular', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            swalAt({
                title: 'Atención anulada',
                html: 'Volvieron <b>' + numAt(d.devueltos, 0) + '</b> movimiento(s) al depósito.',
                icon: 'success'
            }).then(function () { abrirAtencion($('#at_numero').val()); });
        })
        .fail(function (xhr) {
            console.error('[Atenciones] anular:', xhr.status, xhr.responseText);
            var m = 'No se pudo anular la atención.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalAt({ title: 'No se pudo anular', text: m, icon: 'error' });
        });
    });
});


/* =========================================================================
   LA HISTORIA DE UNA MASCOTA
   ========================================================================= */
var HIST_MASC = null;

$(document).on('click', '#btnhistoria', function () {
    HIST_MASC = null;
    $('#hist_masc_buscar').val('');
    $('#hist_masc_resultados').empty();
    $('#hist_contenido').hide();
    $('#hist_vacio').show();
    $('#hist_btn_atender').hide();
    $('#modalhist').modal('show');
    setTimeout(function () { $('#hist_masc_buscar').trigger('focus'); }, 300);
});

function cargarHistoria(codmasc) {
    $('#hist_masc_resultados').empty();

    $.getJSON(URL_AT + '?op=historia', { codmasc: codmasc })
    .done(function (d) {
        if (!d || !d.success || !d.ficha) {
            swalAt({ title: 'Historia', text: (d && d.error) || 'No se pudo leer.', icon: 'error' },
                   'modalhist');
            return;
        }

        HIST_MASC = d.ficha;
        $('#hist_masc_buscar').val(d.ficha.nommasc);
        $('#hist_titulo').text('Historia de ' + (d.ficha.nommasc || ''));
        $('#hist_ficha').html(fichaHtml(d.ficha, d.aplicaciones || []));
        $('#hist_vacio').hide();
        $('#hist_contenido').show();
        $('#hist_btn_atender').show();

        /* ---- atenciones ---- */
        var $ta = $('#tabla_hist_at tbody').empty();
        (d.atenciones || []).forEach(function (a) {
            $ta.append('<tr>' +
                '<td><a href="#" class="hist-at" data-n="' + attrAt(a.numero_atencion) + '">' +
                    txtAt(a.numero_atencion) + '</a></td>' +
                '<td>' + fechaAt(a.fecha, true) + '</td>' +
                '<td>' + txtAt(a.veterinario || '—') + '</td>' +
                '<td>' + txtAt(a.motivo || '—') + '</td>' +
                '<td>' + txtAt(a.diagnostico || '—') + '</td>' +
                '<td class="text-end">' + (a.peso ? numAt(a.peso, 3) : '—') + '</td>' +
                '</tr>');
        });

        if (!(d.atenciones || []).length) {
            $ta.append('<tr><td colspan="6" class="text-muted">Todavía no tiene ninguna atención.</td></tr>');
        }
        $('#hist_pie_at').text((d.atenciones || []).length + ' atención(es).');

        /* ---- aplicaciones ---- */
        var $tp = $('#tabla_hist_ap tbody').empty();
        (d.aplicaciones || []).forEach(function (a) {
            var claseTxt = a.situacion === 'ATRASADA' ? 'txt-atrasada' : '';
            $tp.append('<tr' + (a.situacion === 'ATRASADA' ? ' class="fila-atrasada"' : '') + '>' +
                '<td>' + txtAt(a.nombre_tipo_aplicacion) + '</td>' +
                '<td>' + fechaAt(a.fecha) + '</td>' +
                '<td>' + fechaAt(a.proxima_fecha) + '</td>' +
                '<td class="' + claseTxt + '">' + txtAt(a.situacion) +
                    (a.dias !== null && a.dias !== undefined ? ' (' + numAt(a.dias, 0) + ' días)' : '') +
                    '</td>' +
                '</tr>');
        });

        if (!(d.aplicaciones || []).length) {
            $tp.append('<tr><td colspan="4" class="text-muted">Ninguna todavía.</td></tr>');
        }

        /* ---- la curva de peso ----
           Viene de lo mas viejo a lo mas nuevo, asi que el cambio se
           calcula contra la fila anterior. */
        var $tw = $('#tabla_hist_peso tbody').empty();
        var pesos = d.pesos || [];

        pesos.forEach(function (p, i) {
            var dif = i > 0 ? Number(p.peso) - Number(pesos[i - 1].peso) : null;
            var claseDif = dif === null ? '' : (dif > 0 ? 'text-success' : (dif < 0 ? 'txt-atrasada' : 'text-muted'));

            $tw.append('<tr>' +
                '<td>' + fechaAt(p.fecha) + '</td>' +
                '<td class="text-end">' + numAt(p.peso, 3) + '</td>' +
                '<td class="text-end ' + claseDif + '">' +
                    (dif === null ? '—' : (dif > 0 ? '+' : '') + numAt(dif, 3)) + '</td>' +
                '</tr>');
        });

        if (!pesos.length) {
            $tw.append('<tr><td colspan="3" class="text-muted">Sin pesos registrados.</td></tr>');
            $('#hist_pie_peso').text('');
        } else {
            var primero = Number(pesos[0].peso), ultimo = Number(pesos[pesos.length - 1].peso);
            var tot = ultimo - primero;
            $('#hist_pie_peso').html('Desde el ' + fechaAt(pesos[0].fecha) + ': ' +
                (tot > 0 ? '<b class="text-success">+' : '<b class="txt-atrasada">') +
                numAt(tot, 3) + ' kg</b>.');
        }
    })
    .fail(function (xhr) {
        console.error('[Atenciones] historia:', xhr.status, xhr.responseText);
        swalAt({ title: 'Historia', text: 'No se pudo leer la historia.', icon: 'error' }, 'modalhist');
    });
}

$(document).on('click', '.hist-at', function (e) {
    e.preventDefault();
    var n = $(this).data('n');
    $('#modalhist').modal('hide');
    setTimeout(function () { abrirAtencion(n); }, 400);
});

$(document).on('click', '#hist_btn_atender', function () {
    if (!HIST_MASC) { return; }
    var id = HIST_MASC.codmasc, nombre = HIST_MASC.nommasc;

    $('#modalhist').modal('hide');
    setTimeout(function () {
        nuevaAtencion();
        elegirMascotaAt(id, nombre);
        $('#modalat').modal('show');
    }, 400);
});
