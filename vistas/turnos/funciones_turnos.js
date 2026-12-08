/* =========================================================================
   AGENDA DE TURNOS - JS del modulo

   Quien viene, cuando y con que veterinario.

   'ATENDIDO' NO se pone desde aca: lo pone la atencion cuando la consulta
   se guarda desde el turno. Asi el estado de la agenda no puede mentir
   sobre si hubo consulta.

   Necesita jQuery, Bootstrap, SweetAlert2 y el HTML de
   formulario_turnos.php.
   ========================================================================= */

var URL_TU = '../../controladores/turnos.php';
var URL_AT = '../../controladores/atenciones.php';

var TURNOS = [];
var VETS_T = [];

function attrTu(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function txtTu(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function fechaTu(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})/);
    return m ? m[3] + '/' + m[2] + '/' + m[1] : String(valor);
}

function hoyISOTu() {
    var h = new Date();
    return h.getFullYear() + '-' + String(h.getMonth() + 1).padStart(2, '0')
                           + '-' + String(h.getDate()).padStart(2, '0');
}

/* Suma dias sin pasar por la zona horaria: con new Date('2026-09-27') el
   navegador la interpreta como UTC y en Paraguay puede devolver el dia
   anterior. */
function sumarDiasTu(iso, dias) {
    var p = String(iso).split('-');
    var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    d.setDate(d.getDate() + Number(dias));
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0')
                           + '-' + String(d.getDate()).padStart(2, '0');
}

function csrfTu() { return $('#tur_csrf').val(); }

function swalTu(opciones) {
    var conf = $.extend({}, opciones);
    var m = document.getElementById('modaltur');
    if (m && $(m).hasClass('show')) { conf.target = m; }
    return Swal.fire(conf);
}

function avisoTu(html, clase) {
    $('#tur_aviso').removeClass('alert-danger alert-warning alert-info alert-success')
                   .addClass(clase || 'alert-info').html(html).show();
}


/* =========================================================================
   ARRANQUE Y AGENDA
   ========================================================================= */
$(document).ready(function () {
    $('#t_desde').val(hoyISOTu());
    $('#t_hasta').val(hoyISOTu());

    $.getJSON(URL_TU + '?op=arranque')
    .done(function (d) {
        if (!d || !d.success) { return; }
        VETS_T = d.veterinarios || [];

        var h = '<option value="">Todos</option>';
        var m = '<option value="">—</option>';
        VETS_T.forEach(function (v) {
            h += '<option value="' + attrTu(v.codusu) + '">' + txtTu(v.nomusu) + '</option>';
            m += '<option value="' + attrTu(v.codusu) + '">' + txtTu(v.nomusu) + '</option>';
        });
        $('#t_vet').html(h);
        $('#tur_vet').html(m);
    })
    .fail(function (xhr) { console.error('[Turnos] arranque:', xhr.status, xhr.responseText); });

    cargarAgenda();
});

$(document).on('click', '#t_ver', cargarAgenda);
$(document).on('change', '#t_vet, #t_desde, #t_hasta', cargarAgenda);

$(document).on('click', '#t_hoy', function () {
    $('#t_desde').val(hoyISOTu());
    $('#t_hasta').val(hoyISOTu());
    cargarAgenda();
});

$(document).on('click', '#t_semana', function () {
    var hoy = hoyISOTu();
    $('#t_desde').val(hoy);
    $('#t_hasta').val(sumarDiasTu(hoy, 6));
    cargarAgenda();
});

function cargarAgenda() {
    $('#tabla_turnos tbody').html('<tr><td colspan="9" class="text-muted py-3">Cargando…</td></tr>');

    $.getJSON(URL_TU + '?op=listar', {
        desde:              $('#t_desde').val(),
        hasta:              $('#t_hasta').val(),
        codusu_veterinario: $('#t_vet').val()
    })
    .done(function (d) {
        var $tb = $('#tabla_turnos tbody').empty();

        if (!d || !d.success) {
            $tb.append('<tr><td colspan="9" class="text-danger py-3">' +
                       txtTu((d && d.error) || 'No se pudo leer la agenda.') + '</td></tr>');
            return;
        }

        TURNOS = d.turnos || [];

        if (!TURNOS.length) {
            $tb.append('<tr><td colspan="9" class="text-center text-muted py-4">' +
                       'No hay turnos en ese rango.</td></tr>');
            $('#tur_pie').text('Sin turnos.');
            return;
        }

        var diaAnterior = null;

        TURNOS.forEach(function (t, i) {
            /* Separador por dia: con un rango de una semana, sin esto no se
               entiende donde termina un dia y empieza el otro. */
            if (String(t.dia) !== diaAnterior) {
                diaAnterior = String(t.dia);
                $tb.append('<tr class="table-light"><td colspan="9"><b>' +
                           fechaTu(t.dia) + '</b></td></tr>');
            }

            var clase = t.estado === 'ATENDIDO' ? 'fila-atendido'
                      : (t.estado === 'CANCELADO' ? 'fila-cancelado' : '');

            var botones = '';
            if (t.estado === 'PENDIENTE' || t.estado === 'CONFIRMADO') {
                if (t.estado === 'PENDIENTE') {
                    botones += '<button type="button" class="btn btn-sm btn-soft-success me-1 est-btn" ' +
                               'data-i="' + i + '" data-estado="CONFIRMADO">confirmar</button>';
                }
                botones += '<button type="button" class="btn btn-sm btn-soft-primary me-1 atender" ' +
                           'data-i="' + i + '">atender</button>';
                botones += '<button type="button" class="btn btn-sm btn-soft-warning me-1 est-btn" ' +
                           'data-i="' + i + '" data-estado="AUSENTE">no vino</button>';
                botones += '<button type="button" class="btn btn-sm btn-soft-danger est-btn" ' +
                           'data-i="' + i + '" data-estado="CANCELADO">cancelar</button>';
            } else if (t.estado === 'ATENDIDO' && t.numero_atencion) {
                botones = '<span class="text-muted small">' + txtTu(t.numero_atencion) + '</span>';
            }

            $tb.append('<tr class="' + clase + '">' +
                '<td class="hora-grande">' + txtTu(t.hora) + '</td>' +
                '<td class="text-muted">' + txtTu(t.duracion_minutos) + '</td>' +
                '<td>' + (t.codmasc
                    ? '<a href="#" class="tur-editar" data-i="' + i + '"><b>' + txtTu(t.nommasc) + '</b></a>' +
                      (t.nombre_especie ? ' <span class="text-muted">(' + txtTu(t.nombre_especie) + ')</span>' : '')
                    : '<a href="#" class="tur-editar" data-i="' + i + '">—</a>') + '</td>' +
                '<td>' + txtTu(t.nomclie || '—') + '</td>' +
                '<td>' + txtTu(t.telclie || '—') + '</td>' +
                '<td>' + txtTu(t.veterinario || '—') + '</td>' +
                '<td>' + txtTu(t.motivo || '—') + '</td>' +
                '<td class="est-' + attrTu(t.estado) + '">' + txtTu(t.estado) + '</td>' +
                '<td>' + botones + '</td>' +
                '</tr>');
        });

        $('#tur_pie').html(TURNOS.length + ' turno(s). Tocá la mascota para editar el turno, ' +
            'o <b>atender</b> para abrir la historia clínica con el turno ya enganchado.');
    })
    .fail(function (xhr) {
        console.error('[Turnos] listar:', xhr.status, xhr.responseText);
        $('#tabla_turnos tbody').html('<tr><td colspan="9" class="text-danger py-3">' +
                                      'No se pudo leer la agenda.</td></tr>');
    });
}


/* =========================================================================
   NUEVO / EDITAR
   ========================================================================= */
function limpiarTurno() {
    $('#codigo_turno, #tur_codmasc, #tur_codclie').val('');
    $('#tur_masc_buscar, #tur_motivo, #tur_observacion').val('');
    $('#tur_masc_elegida').text('—');
    $('#tur_masc_resultados').empty();
    $('#tur_fecha').val($('#t_desde').val() || hoyISOTu());
    $('#tur_hora').val('');
    $('#tur_duracion').val(30);
    $('#tur_estado').val('PENDIENTE');
    $('#tur_vet').val($('#t_vet').val() || '');
    $('#tur_aviso').hide();
    $('#tur_btn_borrar').hide();
}

$(document).on('click', '#btnnuevo', function () {
    limpiarTurno();
    $('#tur_titulo').text('Nuevo turno');
    $('#modaltur').modal('show');
    setTimeout(function () { $('#tur_masc_buscar').trigger('focus'); }, 300);
});

$(document).on('click', '.tur-editar', function (e) {
    e.preventDefault();
    var i = Number($(this).data('i'));
    if (isNaN(i) || !TURNOS[i]) { return; }
    var t = TURNOS[i];

    limpiarTurno();
    $('#tur_titulo').text('Turno del ' + fechaTu(t.dia) + ' a las ' + t.hora);
    $('#codigo_turno').val(t.codigo_turno);
    $('#tur_codmasc').val(t.codmasc || '');
    $('#tur_codclie').val(t.codclie || '');
    $('#tur_masc_elegida').text((t.nommasc || '—') + (t.nomclie ? ' · ' + t.nomclie : ''));
    $('#tur_fecha').val(String(t.dia).substr(0, 10));
    $('#tur_hora').val(t.hora);
    $('#tur_duracion').val(t.duracion_minutos);
    $('#tur_vet').val(t.codusu_veterinario || '');
    $('#tur_motivo').val(t.motivo || '');
    $('#tur_observacion').val(t.observacion || '');

    /* Los estados que se ponen a mano. ATENDIDO no esta: lo pone la
       atencion. */
    if (t.estado === 'PENDIENTE' || t.estado === 'CONFIRMADO') {
        $('#tur_estado').val(t.estado);
    }

    if (t.estado === 'ATENDIDO') {
        avisoTu('Este turno ya se atendió (' + txtTu(t.numero_atencion || '') + '). ' +
                'No se puede cambiar: para deshacerlo hay que anular la atención.', 'alert-warning');
        $('#tur_btn_guardar').hide();
    } else {
        $('#tur_btn_guardar').show();
        $('#tur_btn_borrar').show();
    }

    $('#modaltur').modal('show');
});

/* ---- buscador de mascotas ---- */
var tMascTu = null;

$(document).on('input', '#tur_masc_buscar', function () {
    var texto = $.trim($(this).val());
    clearTimeout(tMascTu);
    if (texto.length < 2) { $('#tur_masc_resultados').empty(); return; }

    tMascTu = setTimeout(function () {
        $.getJSON(URL_TU + '?op=mascotas', { q: texto })
        .done(function (d) {
            var $r = $('#tur_masc_resultados').empty();
            if (!d || !d.success || !d.mascotas.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                return;
            }
            d.mascotas.forEach(function (m) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small tur-masc" ' +
                    'data-id="' + attrTu(m.codmasc) + '" data-clie="' + attrTu(m.codclie || '') + '" ' +
                    'data-nombre="' + attrTu(m.nommasc) + '" data-dueno="' + attrTu(m.nomclie || '') + '">' +
                    '<b>' + txtTu(m.nommasc) + '</b>' +
                    '<span class="text-muted">' +
                      (m.nombre_especie ? ' · ' + txtTu(m.nombre_especie) : '') +
                      (m.nomclie ? ' · ' + txtTu(m.nomclie) : '') +
                      (m.telclie ? ' · ' + txtTu(m.telclie) : '') +
                    '</span></button>');
            });
        })
        .fail(function (xhr) { console.error('[Turnos] mascotas:', xhr.status, xhr.responseText); });
    }, 300);
});

$(document).on('click', '.tur-masc', function () {
    $('#tur_codmasc').val($(this).data('id'));
    $('#tur_codclie').val($(this).data('clie'));
    $('#tur_masc_elegida').text($(this).data('nombre') +
        ($(this).data('dueno') ? ' · ' + $(this).data('dueno') : ''));
    $('#tur_masc_buscar').val('');
    $('#tur_masc_resultados').empty();
});

$(document).on('click', '#tur_btn_guardar', function () {

    var faltan = [];
    if (!$('#tur_fecha').val())           { faltan.push('el día'); }
    if (!$('#tur_hora').val())            { faltan.push('la hora'); }
    if (!$.trim($('#tur_codmasc').val())) { faltan.push('la mascota'); }

    if (faltan.length) {
        swalTu({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_TU + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:               csrfTu(),
            codigo_turno:       $('#codigo_turno').val(),
            fecha:              $('#tur_fecha').val(),
            hora:               $('#tur_hora').val(),
            duracion_minutos:   $('#tur_duracion').val(),
            codmasc:            $('#tur_codmasc').val(),
            codclie:            $('#tur_codclie').val(),
            codusu_veterinario: $('#tur_vet').val(),
            motivo:             $.trim($('#tur_motivo').val()),
            estado:             $('#tur_estado').val(),
            observacion:        $.trim($('#tur_observacion').val())
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalTu({ title: 'No se pudo guardar',
                     text: (d && d.error) || 'No se pudo guardar el turno.', icon: 'error' });
            return;
        }
        $('#modaltur').modal('hide');
        cargarAgenda();
    })
    .fail(function (xhr) {
        console.error('[Turnos] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar el turno.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalTu({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});

$(document).on('click', '#tur_btn_borrar', function () {
    var ct = $.trim($('#codigo_turno').val());
    if (!ct) { return; }

    swalTu({
        title: '¿Borrar el turno?',
        text: 'Si la persona avisó que no viene, es mejor marcarlo como cancelado: queda el registro.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Borrar igual', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    })
    .then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_TU + '?op=eliminar', type: 'POST', dataType: 'json',
                 data: { csrf: csrfTu(), codigo_turno: ct } })
        .done(function (d) {
            if (!d || !d.success) {
                swalTu({ title: 'No se pudo borrar', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            $('#modaltur').modal('hide');
            cargarAgenda();
        })
        .fail(function (xhr) {
            console.error('[Turnos] eliminar:', xhr.status, xhr.responseText);
            swalTu({ title: 'No se pudo borrar', text: 'No se pudo borrar el turno.', icon: 'error' });
        });
    });
});


/* =========================================================================
   LOS BOTONES DE UN CLIC
   ========================================================================= */
$(document).on('click', '.est-btn', function () {
    var i = Number($(this).data('i'));
    var estado = $(this).data('estado');
    if (isNaN(i) || !TURNOS[i]) { return; }

    $.ajax({ url: URL_TU + '?op=estado', type: 'POST', dataType: 'json',
             data: { csrf: csrfTu(), codigo_turno: TURNOS[i].codigo_turno, estado: estado } })
    .done(function (d) {
        if (!d || !d.success) {
            Swal.fire({ title: 'No se pudo cambiar',
                        text: (d && d.error) || 'No se pudo cambiar el estado.', icon: 'error' });
            return;
        }
        cargarAgenda();
    })
    .fail(function (xhr) {
        console.error('[Turnos] estado:', xhr.status, xhr.responseText);
        var m = 'No se pudo cambiar el estado.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        Swal.fire({ title: 'No se pudo cambiar', text: m, icon: 'error' });
    });
});

/* ATENDER: lleva a la historia clinica con el turno y la mascota ya
   puestos. El estado 'ATENDIDO' lo pone GuardarAtencion cuando la consulta
   se guarda, no este boton: asi la agenda no puede decir que se atendio
   algo que despues no se cargo. */
$(document).on('click', '.atender', function () {
    var i = Number($(this).data('i'));
    if (isNaN(i) || !TURNOS[i]) { return; }
    var t = TURNOS[i];

    if (!t.codmasc) {
        Swal.fire({
            title: 'Falta la mascota',
            text: 'Para abrir la historia clínica hay que decir qué mascota viene. Editá el turno y elegila.',
            icon: 'warning'
        });
        return;
    }

    window.location.href = '../atenciones/?turno=' + encodeURIComponent(t.codigo_turno) +
                           '&codmasc=' + encodeURIComponent(t.codmasc);
});
