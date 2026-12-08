/* =========================================================================
   MOTIVOS DE AJUSTE DE STOCK

   El formulario de arriba sirve para el alta y para la edicion: con el
   codigo vacio es un alta, con valor es una edicion. Es el mismo criterio
   que usan los demas modulos, solo que aca el formulario esta en la pagina
   en vez de un modal: son cuatro campos y una lista de siete filas, y un
   modal para eso es mas maquinaria que la que el problema pide.

   La baja es logica. Un motivo ya usado en un movimiento de stock no se
   puede borrar -el kardex lo referencia-, asi que se le pone fecha_baja:
   deja de ofrecerse en los ajustes nuevos y los movimientos viejos siguen
   explicados. Por eso la lista muestra tambien los dados de baja, en gris y
   con el boton de reactivar.

   Necesita, en este orden: jQuery, Bootstrap y SweetAlert2.
   ========================================================================= */

var URL_MOT = "../../controladores/motivos_ajuste.php";

function escMot(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}

function avisoMot(texto, clase) {
    var caja = $('#mot_aviso');
    if (!texto) { caja.addClass('d-none').removeClass('alert-danger alert-success').text(''); return; }
    caja.removeClass('d-none alert-danger alert-success')
        .addClass(clase || 'alert-danger')
        .text(texto);
}

function estadoMot(texto, clase) {
    $('#mot_estado').removeClass('text-danger text-success text-muted')
                    .addClass(clase || 'text-muted')
                    .text(texto || '');
}

function limpiarFormMot() {
    $('#mot_codigo').val('');
    $('#mot_nombre').val('');
    $('#mot_tipo').val('SALIDA');
    $('#mot_desc').val('');
    $('#mot_titulo_form').text('Nuevo motivo');
    $('#mot_cancelar').addClass('d-none');
    estadoMot('');
}

function pintarMotivos(motivos) {
    if (!motivos.length) {
        $('#mot_cuerpo').html('<tr><td colspan="5" class="text-muted">Todavía no hay motivos cargados.</td></tr>');
        return;
    }

    var html = '';
    motivos.forEach(function (m) {
        var deBaja = !!m.fecha_baja;
        var usos   = parseInt(m.usos, 10) || 0;

        html += '<tr' + (deBaja ? ' class="mot-baja"' : '') + '>'
             + '<td>' + escMot(m.nombre_motivo)
             + (usos > 0 ? '<div class="mot-usos">usado en ' + usos
                         + (usos === 1 ? ' movimiento' : ' movimientos') + '</div>' : '')
             + '</td>'
             + '<td>' + escMot(m.tipo) + '</td>'
             + '<td class="mot-desc">' + escMot(m.descripcion || '—') + '</td>'
             + '<td>' + (deBaja
                 ? '<span class="badge bg-light text-dark">dado de baja</span>'
                 : '<span class="badge bg-success-subtle text-success">activo</span>') + '</td>'
             + '<td class="text-end">'
             + '<button type="button" class="btn btn-sm btn-light" data-editar="' + escMot(m.codigo_motivo) + '">Editar</button> '
             + (deBaja
                 ? '<button type="button" class="btn btn-sm btn-outline-success" data-reactivar="' + escMot(m.codigo_motivo) + '">Reactivar</button>'
                 : '<button type="button" class="btn btn-sm btn-outline-danger" data-baja="' + escMot(m.codigo_motivo) + '">Dar de baja</button>')
             + '</td>'
             + '</tr>';
    });

    $('#mot_cuerpo').html(html);

    /* Se guardan los datos para que Editar llene el formulario sin volver a
       pedirlos al servidor: son siete filas, ya estan todas en la mano. */
    window.MOTIVOS_CARGADOS = motivos;
}

function cargarMotivos() {
    $.getJSON(URL_MOT + "?op=listar")
        .done(function (r) {
            if (!r || !r.success) {
                avisoMot((r && r.error) || 'No se pudieron leer los motivos.');
                $('#mot_cuerpo').html('');
                return;
            }
            avisoMot('');
            pintarMotivos(r.motivos || []);
        })
        .fail(function (xhr) {
            avisoMot(xhr.status === 401
                ? 'Tu sesión expiró. Volvé a entrar.'
                : 'No se pudieron leer los motivos.');
            $('#mot_cuerpo').html('');
        });
}

/* ------------------------------------------------------------------------
   GUARDAR
   ------------------------------------------------------------------------ */
$(document).on('click', '#mot_guardar', function () {
    var nombre = $.trim($('#mot_nombre').val() || '');

    if (nombre === '') {
        estadoMot('Escribí el nombre del motivo.', 'text-danger');
        $('#mot_nombre').focus();
        return;
    }

    var $boton = $(this);
    $boton.prop('disabled', true);
    estadoMot('Guardando…');

    $.ajax({
        url: URL_MOT + "?op=guardar",
        type: "POST",
        dataType: "json",
        data: {
            codigo_motivo: $('#mot_codigo').val(),
            nombre_motivo: nombre,
            tipo:          $('#mot_tipo').val(),
            descripcion:   $.trim($('#mot_desc').val() || ''),
            csrf:          $('#mot_csrf').val()
        }
    })
    .done(function (r) {
        /* Se mira el "success" en vez de dar por hecho que salió bien. */
        if (!r || !r.success) {
            estadoMot((r && r.error) || 'No se pudo guardar.', 'text-danger');
            return;
        }
        limpiarFormMot();
        estadoMot(r.era_alta ? 'Motivo creado.' : 'Cambios guardados.', 'text-success');
        cargarMotivos();
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar.';
        try {
            var r = JSON.parse(xhr.responseText);
            if (r && r.error) { msg = r.error; }
        } catch (e) { /* llegó algo que no era JSON */ }
        if (xhr.status === 401) { msg = 'Tu sesión expiró. Volvé a entrar.'; }
        if (xhr.status === 403) { msg = 'Recargá la página y volvé a intentar.'; }
        estadoMot(msg, 'text-danger');
    })
    .always(function () { $boton.prop('disabled', false); });
});

$(document).on('click', '#mot_cancelar', limpiarFormMot);

/* ------------------------------------------------------------------------
   EDITAR
   ------------------------------------------------------------------------ */
$(document).on('click', '#mot_cuerpo button[data-editar]', function () {
    var cod = String($(this).data('editar'));
    var m = (window.MOTIVOS_CARGADOS || []).filter(function (x) {
        return String(x.codigo_motivo) === cod;
    })[0];
    if (!m) { return; }

    $('#mot_codigo').val(m.codigo_motivo);
    $('#mot_nombre').val(m.nombre_motivo);
    $('#mot_tipo').val(m.tipo);
    $('#mot_desc').val(m.descripcion || '');
    $('#mot_titulo_form').text('Editar ' + m.nombre_motivo);
    $('#mot_cancelar').removeClass('d-none');
    estadoMot('');

    $('html, body').animate({ scrollTop: $('#mot_wrap').offset().top - 70 }, 200);
    $('#mot_nombre').focus();
});

/* ------------------------------------------------------------------------
   BAJA Y REACTIVACION
   ------------------------------------------------------------------------ */
function cambiarEstadoMot(operacion, codigo) {
    $.ajax({
        url: URL_MOT + "?op=" + operacion,
        type: "POST",
        dataType: "json",
        data: { codigo_motivo: codigo, csrf: $('#mot_csrf').val() }
    })
    .done(function (r) {
        if (!r || !r.success) {
            avisoMot((r && r.error) || 'No se pudo cambiar el motivo.');
            return;
        }
        avisoMot('');
        cargarMotivos();
    })
    .fail(function (xhr) {
        avisoMot(xhr.status === 401
            ? 'Tu sesión expiró. Volvé a entrar.'
            : 'No se pudo cambiar el motivo.');
    });
}

$(document).on('click', '#mot_cuerpo button[data-baja]', function () {
    var cod = $(this).data('baja');
    swal.fire({
        title: 'Dar de baja',
        text: 'El motivo deja de ofrecerse en los ajustes nuevos. Los movimientos que ya lo usaron lo conservan, y se puede reactivar.',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Dar de baja',
        cancelButtonText: 'Cancelar'
    }).then(function (res) {
        if (res.value) { cambiarEstadoMot('eliminar', cod); }
    });
});

$(document).on('click', '#mot_cuerpo button[data-reactivar]', function () {
    cambiarEstadoMot('reactivar', $(this).data('reactivar'));
});

$(document).ready(cargarMotivos);
