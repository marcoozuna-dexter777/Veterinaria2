/* =========================================================================
   VACUNAS Y DESPARASITACIONES - JS del modulo

   Lo que le toca a cada mascota. El recordatorio mira solo la ULTIMA
   aplicacion de cada par (mascota, tipo): si a Firulais le dieron la
   antirrabica en 2025 y en 2026, la que manda es la de 2026.

   La proxima fecha se calcula al aplicar y queda congelada. Si manana
   alguien cambia el intervalo del catalogo, lo ya aplicado conserva la
   fecha con la que se le dijo al dueno que volviera.

   Necesita jQuery, Bootstrap, SweetAlert2 y el HTML de
   formulario_vacunas.php.
   ========================================================================= */

var URL_VA = '../../controladores/vacunas.php';

var PENDIENTES = [];
var TIPOS      = [];
var VETS       = [];

function attrVa(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtVa(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function numVa(v, dec) {
    var n = Number(v);
    if (isNaN(n)) { return '0'; }
    return n.toLocaleString('es-PY', { minimumFractionDigits: 0,
                                       maximumFractionDigits: (dec === undefined ? 2 : dec) });
}

function fechaVa(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})/);
    return m ? m[3] + '/' + m[2] + '/' + m[1] : String(valor);
}

function hoyISOVa() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

/* Suma dias a una fecha 'aaaa-mm-dd' sin pasar por la zona horaria: con
   new Date('2026-09-27') el navegador la interpreta como UTC y en Paraguay
   puede devolver el dia anterior. */
function sumarDias(iso, dias) {
    var p = String(iso).split('-');
    var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    d.setDate(d.getDate() + Number(dias));
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0')
                           + '-' + String(d.getDate()).padStart(2, '0');
}

/* Suma MESES, igual que DATEADD(MONTH, ...) en la base: una revacunacion
   anual cae el mismo dia del ano que viene, no 360 dias despues. Si el dia
   no existe en el mes destino (un 31 de enero mas un mes) se queda en el
   ultimo dia de ese mes, que es lo que hace SQL Server. */
function sumarMeses(iso, meses) {
    var p = String(iso).split('-');
    var anio = Number(p[0]), mes = Number(p[1]) - 1, dia = Number(p[2]);
    var d = new Date(anio, mes + Number(meses), 1);
    var ultimo = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
    d.setDate(Math.min(dia, ultimo));
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0')
                           + '-' + String(d.getDate()).padStart(2, '0');
}

function csrfVa() { return $('#vac_csrf').val(); }

function swalVa(opciones) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById('modalapl');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

function avisoVa(html, clase) {
    $('#apl_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
                   .addClass(clase || 'alert-info').html(html).show();
}


/* =========================================================================
   ARRANQUE Y LISTADO
   ========================================================================= */
$(document).ready(function () {
    $.getJSON(URL_VA + '?op=arranque')
    .done(function (d) {
        if (!d || !d.success) { return; }
        TIPOS = d.tipos || [];
        VETS  = d.veterinarios || [];
        pintarCombos();
    })
    .fail(function (xhr) { console.error('[Vacunas] arranque:', xhr.status, xhr.responseText); });

    cargarPendientes();
});

function pintarCombos() {
    var h = '<option value="">Elegí…</option>';
    TIPOS.forEach(function (t) {
        h += '<option value="' + attrVa(t.codigo_tipo_aplicacion) + '" ' +
             'data-dias="'  + attrVa(t.dias_proxima  === null || t.dias_proxima  === undefined ? '' : t.dias_proxima)  + '" ' +
             'data-meses="' + attrVa(t.meses_proxima === null || t.meses_proxima === undefined ? '' : t.meses_proxima) + '">' +
             txtVa(t.nombre_tipo_aplicacion) + ' (' + txtVa(t.clase) + ')</option>';
    });
    $('#apl_tipo').html(h);

    var v = '<option value="">—</option>';
    VETS.forEach(function (x) {
        v += '<option value="' + attrVa(x.codusu) + '">' + txtVa(x.nomusu) + '</option>';
    });
    $('#apl_vet').html(v);
}

$(document).on('change', '#vac_dias', cargarPendientes);

function cargarPendientes() {
    $('#tabla_pend tbody').html('<tr><td colspan="9" class="text-muted py-3">Cargando…</td></tr>');

    $.getJSON(URL_VA + '?op=pendientes', { dias: $('#vac_dias').val() })
    .done(function (d) {
        var $tb = $('#tabla_pend tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="9" class="text-danger py-3">' +
                       txtVa((d && d.error) || 'No se pudo leer.') + '</td></tr>');
            return;
        }

        PENDIENTES = d.pendientes || [];

        var atrasadas = 0, hoy = 0, porvencer = 0;
        PENDIENTES.forEach(function (p) {
            if (p.situacion === 'ATRASADA')        { atrasadas++; }
            else if (p.situacion === 'HOY')        { hoy++; }
            else                                   { porvencer++; }
        });

        $('#k_atrasadas').text(numVa(atrasadas, 0));
        $('#k_hoy').text(numVa(hoy, 0));
        $('#k_porvencer').text(numVa(porvencer, 0));

        if (!PENDIENTES.length) {
            $tb.append('<tr><td colspan="9" class="text-center text-muted py-4">' +
                       'No hay nada pendiente en ese plazo.</td></tr>');
            $('#vac_pie').text('Sin resultados.');
            return;
        }

        PENDIENTES.forEach(function (p, i) {
            var clase = p.situacion === 'ATRASADA' ? 'fila-atrasada'
                      : p.situacion === 'HOY' ? 'fila-hoy' : '';
            var claseTxt = p.situacion === 'ATRASADA' ? 'txt-atrasada'
                         : p.situacion === 'HOY' ? 'txt-hoy' : '';

            $tb.append('<tr class="' + clase + '">' +
                '<td class="' + claseTxt + '">' + txtVa(p.situacion) + '</td>' +
                '<td>' + fechaVa(p.proxima_fecha) + '</td>' +
                '<td class="text-end">' + numVa(p.dias, 0) + '</td>' +
                '<td><b>' + txtVa(p.nommasc) + '</b>' +
                    (p.nombre_especie ? ' <span class="text-muted">(' + txtVa(p.nombre_especie) + ')</span>' : '') +
                    '</td>' +
                '<td>' + txtVa(p.nomclie || '—') + '</td>' +
                '<td>' + txtVa(p.telclie || '—') + '</td>' +
                '<td>' + txtVa(p.nombre_tipo_aplicacion) + '</td>' +
                '<td>' + fechaVa(p.ultima_vez) + '</td>' +
                '<td><button type="button" class="btn btn-sm btn-soft-success aplicar-ya" data-i="' + i + '">' +
                    'aplicar</button></td>' +
                '</tr>');
        });

        $('#vac_pie').html(PENDIENTES.length + ' pendiente(s). ' +
            'Tocá <b>aplicar</b> en una fila para registrarla con la mascota y el tipo ya puestos.');
    })
    .fail(function (xhr) {
        console.error('[Vacunas] pendientes:', xhr.status, xhr.responseText);
        $('#tabla_pend tbody').html('<tr><td colspan="9" class="text-danger py-3">' +
                                    'No se pudo leer lo pendiente.</td></tr>');
    });
}


/* =========================================================================
   APLICAR
   ========================================================================= */
function limpiarAplicacion() {
    $('#apl_codmasc').val('');
    $('#apl_masc_buscar, #apl_lote, #apl_observacion').val('');
    $('#apl_masc_elegida').text('—');
    $('#apl_masc_resultados').empty();
    $('#apl_tipo, #apl_vet').val('');
    $('#apl_fecha').val(hoyISOVa());
    $('#apl_proxima').val('');
    $('#apl_aviso').hide();
    $('#apl_historial').hide();
    $('#tabla_apl_hist tbody').empty();
    $('#apl_tipo_pista').text('El intervalo sale del catálogo y se puede cambiar.');
}

$(document).on('click', '#btnnuevo', function () {
    limpiarAplicacion();
    $('#apl_titulo').text('Aplicar vacuna o desparasitación');
    $('#modalapl').modal('show');
    setTimeout(function () { $('#apl_masc_buscar').trigger('focus'); }, 300);
});

/* Desde una fila pendiente: la mascota y el tipo ya vienen puestos, que es
   el 90% de las veces que se usa esta pantalla. */
$(document).on('click', '.aplicar-ya', function () {
    var i = Number($(this).data('i'));
    if (isNaN(i) || !PENDIENTES[i]) { return; }
    var p = PENDIENTES[i];

    limpiarAplicacion();
    $('#apl_titulo').text('Aplicar a ' + (p.nommasc || ''));
    elegirMascota(p.codmasc, p.nommasc, p.nomclie);
    $('#apl_tipo').val(p.codigo_tipo_aplicacion).trigger('change');

    avisoVa('Le tocaba el <b>' + fechaVa(p.proxima_fecha) + '</b>' +
            (p.situacion === 'ATRASADA' ? ', así que está <b>atrasada</b>' : '') +
            '. La última vez fue el ' + fechaVa(p.ultima_vez) + '.',
            p.situacion === 'ATRASADA' ? 'alert-warning' : 'alert-info');

    $('#modalapl').modal('show');
});

/* ---- buscador de mascotas ---- */
var tMascVa = null;

$(document).on('input', '#apl_masc_buscar', function () {
    var texto = $.trim($(this).val());
    clearTimeout(tMascVa);
    if (texto.length < 2) { $('#apl_masc_resultados').empty(); return; }

    /* Se espera a que deje de tipear: sin esto sale una consulta por tecla. */
    tMascVa = setTimeout(function () {
        $.getJSON(URL_VA + '?op=mascotas', { q: texto })
        .done(function (d) {
            var $r = $('#apl_masc_resultados').empty();
            if (!d || !d.success || !d.mascotas.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                return;
            }
            d.mascotas.forEach(function (m) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small apl-masc" ' +
                    'data-id="' + attrVa(m.codmasc) + '" data-nombre="' + attrVa(m.nommasc) + '" ' +
                    'data-dueno="' + attrVa(m.nomclie || '') + '">' +
                    '<b>' + txtVa(m.nommasc) + '</b>' +
                    '<span class="text-muted">' +
                      (m.nombre_especie ? ' · ' + txtVa(m.nombre_especie) : '') +
                      (m.nomclie ? ' · ' + txtVa(m.nomclie) : '') +
                    '</span>' +
                    (Number(m.atrasadas) > 0
                        ? '<span class="float-end txt-atrasada">' + m.atrasadas + ' atrasada(s)</span>' : '') +
                    (Number(m.fallecida) === 1 ? '<span class="float-end text-muted">fallecida</span>' : '') +
                    '</button>');
            });
        })
        .fail(function (xhr) { console.error('[Vacunas] mascotas:', xhr.status, xhr.responseText); });
    }, 300);
});

$(document).on('click', '.apl-masc', function () {
    elegirMascota($(this).data('id'), $(this).data('nombre'), $(this).data('dueno'));
});

function elegirMascota(codmasc, nombre, dueno) {
    $('#apl_codmasc').val(codmasc);
    $('#apl_masc_elegida').text(nombre + (dueno ? ' · ' + dueno : ''));
    $('#apl_masc_buscar').val('');
    $('#apl_masc_resultados').empty();
    cargarHistorial(codmasc);
}

/* Lo que esa mascota ya tiene: evita aplicar dos veces lo mismo el mismo
   dia, que es el error mas comun del mostrador. */
function cargarHistorial(codmasc) {
    $.getJSON(URL_VA + '?op=pendientes', { codmasc: codmasc, dias: 730 })
    .done(function (d) {
        var $tb = $('#tabla_apl_hist tbody').empty();
        if (!d || !d.success || !d.pendientes.length) { $('#apl_historial').hide(); return; }

        d.pendientes.forEach(function (p) {
            var claseTxt = p.situacion === 'ATRASADA' ? 'txt-atrasada'
                         : p.situacion === 'HOY' ? 'txt-hoy' : '';
            $tb.append('<tr>' +
                '<td>' + txtVa(p.nombre_tipo_aplicacion) + '</td>' +
                '<td>' + fechaVa(p.ultima_vez) + '</td>' +
                '<td>' + fechaVa(p.proxima_fecha) + '</td>' +
                '<td class="' + claseTxt + '">' + txtVa(p.situacion) + '</td>' +
                '</tr>');
        });
        $('#apl_historial').show();
    });
}

/* Al elegir qué se aplica, se propone la próxima fecha con el intervalo
   del catálogo. */
$(document).on('change', '#apl_tipo, #apl_fecha', function () {
    var $op   = $('#apl_tipo option:selected');
    var dias  = $op.data('dias');
    var meses = $op.data('meses');
    var fecha = $('#apl_fecha').val() || hoyISOVa();
    var hay   = function (v) { return v !== undefined && v !== null && v !== ''; };

    if (!hay(dias) && !hay(meses)) {
        $('#apl_proxima').val('');
        $('#apl_tipo_pista').text('Este tipo no lleva refuerzo: no se propone próxima fecha.');
        return;
    }

    /* El catalogo tiene dos intervalos distintos y la base los usa
       distinto: dias_entre_dosis mientras falten dosis iniciales, y
       meses_revacunacion despues. Antes aca se convertian los meses a dias
       (12 x 30) y la fecha propuesta caia cinco dias antes que la que
       calcula la base: una anual cargada el 23 de octubre proponia el 18 de
       octubre. Se propone con la misma cuenta que la base. */
    if (hay(dias)) {
        $('#apl_proxima').val(sumarDias(fecha, dias));
        $('#apl_tipo_pista').html('El catálogo dice <b>' + dias + ' días</b> hasta la dosis que sigue. ' +
            'Cambiá la próxima fecha si este caso es distinto (un cachorro no es un adulto).');
        return;
    }

    $('#apl_proxima').val(sumarMeses(fecha, meses));
    $('#apl_tipo_pista').html('El catálogo dice <b>' + meses + ' mes(es)</b> hasta el refuerzo. ' +
        'Cambiá la próxima fecha si este caso es distinto (un cachorro no es un adulto).');
});

$(document).on('click', '#apl_btn_guardar', function () {

    var faltan = [];
    if (!$.trim($('#apl_codmasc').val())) { faltan.push('la mascota'); }
    if (!$('#apl_tipo').val())            { faltan.push('qué se aplica'); }

    if (faltan.length) {
        swalVa({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_VA + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:                   csrfVa(),
            codmasc:                $('#apl_codmasc').val(),
            codigo_tipo_aplicacion: $('#apl_tipo').val(),
            fecha:                  $('#apl_fecha').val(),
            proxima_fecha:          $('#apl_proxima').val(),
            codusu_veterinario:     $('#apl_vet').val(),
            numero_lote:            $.trim($('#apl_lote').val()),
            observacion:            $.trim($('#apl_observacion').val())
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalVa({ title: 'No se pudo registrar',
                     text: (d && d.error) || 'No se pudo registrar la aplicación.', icon: 'error' });
            return;
        }
        $('#modalapl').modal('hide');
        Swal.fire({
            title: 'Aplicada',
            html: txtVa(d.nombre || '') +
                  (d.proxima_fecha ? '<br>La próxima le toca el <b>' + fechaVa(d.proxima_fecha) + '</b>.'
                                   : '<br>Este tipo no lleva refuerzo.'),
            icon: 'success'
        }).then(cargarPendientes);
    })
    .fail(function (xhr) {
        console.error('[Vacunas] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo registrar la aplicación.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalVa({ title: 'No se pudo registrar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   COPIAR LA LISTA

   Separada por tabulaciones: se pega directo en Excel o en un mensaje. Es
   lo que se usa para hacer las llamadas del dia.
   ========================================================================= */
$(document).on('click', '#vac_copiar', function () {
    if (!PENDIENTES.length) { return; }

    var filas = [['SITUACION','LE TOCA','MASCOTA','DUENO','TELEFONO','QUE','ULTIMA VEZ'].join('\t')];

    PENDIENTES.forEach(function (p) {
        filas.push([
            p.situacion, fechaVa(p.proxima_fecha), p.nommasc,
            p.nomclie || '', p.telclie || '',
            p.nombre_tipo_aplicacion, fechaVa(p.ultima_vez)
        ].join('\t'));
    });

    var texto = filas.join('\n');

    /* El portapapeles moderno necesita https o localhost; si no esta, se
       cae al textarea de toda la vida en vez de no hacer nada. */
    if (navigator.clipboard && window.isSecureContext) {
        navigator.clipboard.writeText(texto).then(ok, alaVieja);
    } else {
        alaVieja();
    }

    function alaVieja() {
        var $t = $('<textarea>').val(texto).css({ position: 'fixed', opacity: 0 }).appendTo('body');
        $t[0].select();
        try { document.execCommand('copy'); ok(); }
        catch (e) { Swal.fire({ title: 'No se pudo copiar', text: 'Copiá la tabla a mano.', icon: 'error' }); }
        $t.remove();
    }

    function ok() {
        Swal.fire({ title: 'Lista copiada',
                    text: 'Son ' + PENDIENTES.length + ' llamada(s). Pegala en Excel o en un mensaje.',
                    icon: 'success', timer: 2200, showConfirmButton: false });
    }
});


/* =========================================================================
   LO QUE YA SE LE APLICO, Y COMO SACAR UNA VACUNA CARGADA POR ERROR

   Faltaba esto: el procedimiento, el modelo y el op=anular ya existian, pero
   no habia ninguna lista desde donde elegir QUE anular. El recordatorio de
   arriba no sirve, porque muestra una fila por par (mascota, tipo) y la
   aplicacion equivocada es justamente la que tapa a la verdadera: mientras
   este ahi, el dueno nunca va a recibir la llamada que le corresponde.

   Lo anulado se muestra tachado en vez de desaparecer. En este sistema nada
   se borra, y quien mira el historial tiene que poder ver que hubo una
   vacuna y que se dio de baja, con el motivo y quien la dio.
   ========================================================================= */
var APL_MASC = [];
var tHistVa = null;

$(document).on('input', '#hist_apl_buscar', function () {
    var texto = $.trim($(this).val());
    clearTimeout(tHistVa);
    if (texto.length < 2) { $('#hist_apl_resultados').empty(); return; }

    /* Se espera a que deje de tipear: sin esto sale una consulta por tecla. */
    tHistVa = setTimeout(function () {
        $.getJSON(URL_VA + '?op=mascotas', { q: texto })
        .done(function (d) {
            var $r = $('#hist_apl_resultados').empty();
            if (!d || !d.success || !d.mascotas.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                return;
            }
            d.mascotas.forEach(function (m) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small hist-masc" ' +
                    'data-id="' + attrVa(m.codmasc) + '" data-nombre="' + attrVa(m.nommasc) + '" ' +
                    'data-dueno="' + attrVa(m.nomclie || '') + '">' +
                    '<b>' + txtVa(m.nommasc) + '</b>' +
                    '<span class="text-muted">' +
                      (m.nombre_especie ? ' · ' + txtVa(m.nombre_especie) : '') +
                      (m.nomclie ? ' · ' + txtVa(m.nomclie) : '') +
                    '</span>' +
                    '</button>');
            });
        })
        .fail(function (xhr) { console.error('[Vacunas] mascotas (historial):', xhr.status, xhr.responseText); });
    }, 300);
});

$(document).on('click', '.hist-masc', function () {
    var id = $(this).data('id');
    $('#hist_apl_codmasc').val(id);
    $('#hist_apl_buscar').val($(this).data('nombre'));
    $('#hist_apl_resultados').empty();
    $('#hist_apl_elegida').html('Historial de <b>' + txtVa($(this).data('nombre')) + '</b>' +
        ($(this).data('dueno') ? ' · ' + txtVa($(this).data('dueno')) : '') + '.');
    cargarAplicacionesMascota(id);
});

function cargarAplicacionesMascota(codmasc) {
    var $tb = $('#tabla_apl_masc tbody').empty();
    $('#hist_apl_pie').text('Cargando…');

    $.getJSON(URL_VA + '?op=aplicaciones', { codmasc: codmasc })
    .done(function (d) {
        if (!d || !d.success) {
            $('#hist_apl_pie').text((d && d.error) || 'No se pudo leer el historial.');
            return;
        }

        APL_MASC = d.aplicaciones || [];

        if (!APL_MASC.length) {
            $tb.append('<tr><td colspan="8" class="text-center text-muted py-4">' +
                       'A esta mascota todavía no se le aplicó nada.</td></tr>');
            $('#hist_apl_pie').text('Sin aplicaciones.');
            return;
        }

        APL_MASC.forEach(function (a, i) {
            var anulada = Number(a.anulada) === 1;

            $tb.append('<tr class="' + (anulada ? 'fila-anulada' : '') + '">' +
                '<td>' + fechaVa(a.fecha) + '</td>' +
                '<td>' + txtVa(a.nombre_tipo_aplicacion) +
                    (anulada
                        ? '<span class="nota-baja">ANULADA el ' + fechaVa(a.fecha_baja) +
                          (a.anulo ? ' por ' + txtVa(a.anulo) : '') +
                          (a.motivo_anulacion ? ' · ' + txtVa(a.motivo_anulacion) : '') + '</span>'
                        : '') +
                    (a.observacion ? '<span class="d-block text-muted" style="font-size:.75rem">' +
                                     txtVa(a.observacion) + '</span>' : '') +
                '</td>' +
                '<td class="text-end">' + txtVa(a.dosis_numero || '—') + '</td>' +
                '<td>' + fechaVa(a.proxima_fecha) + '</td>' +
                '<td>' + txtVa(a.numero_lote || '—') + '</td>' +
                '<td>' + txtVa(a.veterinario || '—') + '</td>' +
                '<td>' + txtVa(a.numero_atencion || '—') + '</td>' +
                '<td>' + (anulada ? '' :
                    '<button type="button" class="btn btn-sm btn-soft-danger apl-anular" data-i="' + i + '">' +
                    'anular</button>') + '</td>' +
                '</tr>');
        });

        var vivas = APL_MASC.filter(function (a) { return Number(a.anulada) !== 1; }).length;
        $('#hist_apl_pie').html(APL_MASC.length + ' aplicación(es) en total, <b>' + vivas + '</b> en pie. ' +
            'Anular una vacuna no mueve stock: lo que se descontó del depósito, si se descontó, ' +
            'fue el consumo de la atención, y eso se deshace anulando la atención.');
    })
    .fail(function (xhr) {
        console.error('[Vacunas] aplicaciones:', xhr.status, xhr.responseText);
        $('#hist_apl_pie').text('No se pudo leer el historial.');
    });
}

$(document).on('click', '.apl-anular', function () {
    var i = Number($(this).data('i'));
    if (isNaN(i) || !APL_MASC[i]) { return; }
    var a = APL_MASC[i];

    Swal.fire({
        title: '¿Anular esta aplicación?',
        html: '<b>' + txtVa(a.nombre_tipo_aplicacion) + '</b> del ' + fechaVa(a.fecha) +
              (a.numero_lote ? ', lote ' + txtVa(a.numero_lote) : '') + '.<br>' +
              'La fila queda a la vista, tachada y con el motivo.<br>' +
              '<small>Si esta era la última de su tipo, el recordatorio va a volver a ' +
              'mostrar la anterior.</small>',
        input: 'text', inputLabel: 'Motivo (opcional)',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, anular', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_VA + '?op=anular', type: 'POST', dataType: 'json',
                 data: { csrf: csrfVa(), codigo_aplicacion: a.codigo_aplicacion, motivo: r.value || '' } })
        .done(function (d) {
            if (!d || !d.success) {
                Swal.fire({ title: 'No se pudo anular', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            Swal.fire({ title: 'Aplicación anulada', icon: 'success',
                        timer: 1600, showConfirmButton: false })
            .then(function () {
                cargarAplicacionesMascota($('#hist_apl_codmasc').val());
                /* El recordatorio cambia: si esta era la ultima de su tipo,
                   ahora manda la anterior. */
                cargarPendientes();
            });
        })
        .fail(function (xhr) {
            console.error('[Vacunas] anular:', xhr.status, xhr.responseText);
            var m = 'No se pudo anular la aplicación.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            Swal.fire({ title: 'No se pudo anular', text: m, icon: 'error' });
        });
    });
});
