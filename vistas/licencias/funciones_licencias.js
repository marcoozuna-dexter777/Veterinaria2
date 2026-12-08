/* =========================================================================
   VACACIONES Y PERMISOS - comportamiento de la pantalla

   Mismo esqueleto que funciones_asistencia.js. Lo propio de este modulo:

     - una licencia YA RESPONDIDA no se edita. Se anula y se hace otra. Si se
       pudiera editar, alguien podria cambiar las fechas despues de que se
       aprobaron y el que firmo habria firmado otra cosa. Los campos se
       bloquean y el boton Guardar desaparece;
     - Aprobar y Rechazar solo aparecen mientras esta SOLICITADA;
     - con tipo VACACIONES se muestra el saldo del año.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, Listar.js y
   SweetAlert2.
   ========================================================================= */

var URL_LICENCIAS = '../../controladores/licencias.php';

var CONFIG_LISTADO = {
    tableId:         '#tabla_datos',
    ajaxUrl:         URL_LICENCIAS + '?op=listar',
    exportTitle:     'Vacaciones y Permisos',
    linkColumnIndex: 1,   /* la 0 es la columna de seleccion */
    linkClass:       'li-link',
    linkDataAttr:    'codigo_licencia'
};

var CACHE_COMBOS = null;

$(document).ready(function () {

    /* errMode 'none' seria "callar el error", no manejarlo: si el endpoint
       devuelve un fatal de PHP en vez de JSON, la tabla se queda con las
       filas viejas y el usuario cree que eso es el resultado. */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar, '
                + 'asi que lo que ves en pantalla puede no estar actualizado.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO);
    cargarCombos();
});


/* =========================================================================
   LOS COMBOS

   Devuelve una promesa para que al abrir una licencia se pueda esperar: sin
   eso, el .val() cae sobre un <select> que todavia tiene una sola opcion y
   el campo queda en "Seleccione…" aunque el registro tenga valor.
   ========================================================================= */
function cargarCombos() {
    if (CACHE_COMBOS) { return $.Deferred().resolve(CACHE_COMBOS).promise(); }

    return $.getJSON(URL_LICENCIAS + '?op=combos').then(function (d) {
        if (!d || d.success !== true) {
            console.error('[Licencias] no se pudieron leer los combos.');
            return null;
        }
        CACHE_COMBOS = d;

        var $e = $('#codemp');
        $e.find('option:not(:first)').remove();
        $.each(d.empleados || [], function (i, x) {
            $e.append($('<option>').val(x.codemp).text(x.nombre));
        });

        var $t = $('#tipo');
        $t.find('option:not(:first)').remove();
        $.each(d.tipos || [], function (i, x) {
            $t.append($('<option>').val(x).text(x));
        });

        return d;
    });
}


/* Abrir un registro desde el enlace del codigo.

   Delegado en document: #tabla_datos se destruye y se vuelve a crear en cada
   recarga, asi que el handler no puede colgar del elemento. */
$(document).on('click', '#tabla_datos .li-link', function (e) {
    e.preventDefault();
    var codigo = $(this).data('id');
    if (codigo === undefined || codigo === null || codigo === '' || codigo === 'undefined') {
        codigo = $.trim($(this).text());
    }
    if (codigo === '') { return; }
    $('#lbltitulo').html('Licencia');
    editar(codigo);
});


/* =========================================================================
   NUEVA SOLICITUD
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {
    $('#li_form')[0].reset();
    $('#codigo_licencia').val('');
    $('#lbltitulo').html('Nueva Solicitud');
    $('#li_estado_caja').hide();
    $('#li_saldo').hide().html('');
    $('#btneliminar, #btnaprobar, #btnrechazar').hide();
    $('#btnguardar').show();
    bloquearCampos(false);
    $('#modallic').modal('show');
});


/* Los dias habiles se calculan al elegir las fechas, pero el campo queda
   editable: el sistema no tiene tabla de feriados, asi que esto es el tope y
   quien carga sabe si cayo uno en el medio.

   Se cuentan como texto, sin construir Date: 'AAAA-MM-DD' se compara bien
   como cadena, y un Date armado desde ese texto se toma como UTC y en
   Paraguay corre un dia. */
$(document).on('change', '#fecha_desde, #fecha_hasta', function () {
    var d = $('#fecha_desde').val(), h = $('#fecha_hasta').val();
    if (!d || !h || h < d) { return; }

    var ini = new Date(d + 'T12:00:00');   /* mediodia: inmune al huso */
    var fin = new Date(h + 'T12:00:00');
    var n = 0;
    for (var x = new Date(ini); x <= fin; x.setDate(x.getDate() + 1)) {
        var dia = x.getDay();              /* 0 = domingo, 6 = sabado */
        if (dia !== 0 && dia !== 6) { n++; }
    }
    $('#dias_habiles').val(n);
    mostrarSaldo();
});

$(document).on('change', '#tipo, #codemp', mostrarSaldo);


/* =========================================================================
   EL SALDO DE VACACIONES

   Solo para tipo VACACIONES: en un permiso por duelo el saldo no viene al
   caso y seria ruido.
   ========================================================================= */
function mostrarSaldo() {
    var $c = $('#li_saldo');
    if ($('#tipo').val() !== 'VACACIONES' || !$('#codemp').val() || !$('#fecha_desde').val()) {
        $c.hide();
        return;
    }

    var anio = $('#fecha_desde').val().substring(0, 4);
    var codemp = $('#codemp').val();

    $.getJSON(URL_LICENCIAS + '?op=saldos&anio=' + encodeURIComponent(anio), function (d) {
        if (!d || d.success !== true) { $c.hide(); return; }

        var s = null;
        $.each(d.saldos || [], function (i, x) {
            if (String(x.codemp) === String(codemp)) { s = x; return false; }
        });
        if (!s) { $c.hide(); return; }

        if (s.le_tocan === null || s.le_tocan === undefined || s.le_tocan === '') {
            /* Sin fecha de ingreso no se puede calcular la antiguedad, y
               "no se sabe" no es lo mismo que "cero". */
            $c.html('No se puede calcular el saldo: a este empleado le falta la '
                  + '<b>fecha de ingreso</b> en su legajo.').show();
            return;
        }

        var tocan = parseInt(s.le_tocan, 10);
        var toma  = parseInt(s.tomados, 10) || 0;
        var pide  = parseInt($('#dias_habiles').val(), 10) || 0;
        var queda = tocan - toma - pide;

        var txt = 'Vacaciones ' + anio + ': le tocan <b>' + tocan + '</b> días, '
                + 'ya tomó <b>' + toma + '</b>';
        if (pide > 0) { txt += ', pide <b>' + pide + '</b>'; }
        txt += '. Quedarían <b' + (queda < 0 ? ' class="li-pasado"' : '') + '>' + queda + '</b>.';
        if (queda < 0) { txt += ' <span class="li-pasado">Se pasa del saldo.</span>'; }

        $c.html(txt).show();
    });
}


/* =========================================================================
   QUE SE PUEDE HACER SEGUN EL ESTADO

   Una licencia respondida no se edita. Se bloquean los campos y se saca
   Guardar: dejar el boton y que el servidor rechace seria hacerle escribir
   a alguien un cambio que nunca se iba a guardar.
   ========================================================================= */
function bloquearCampos(bloquear) {
    $('#li_form').find('select, input, textarea').not('[name=csrf]').prop('disabled', bloquear);
}

function aplicarEstado(estado) {
    var e = String(estado || '').toUpperCase();

    $('#li_estado').attr('class', 'li-estado ' + e.toLowerCase()).text(e);
    $('#li_estado_caja').show();

    var solicitada = (e === 'SOLICITADA');

    $('#btnaprobar').toggle(solicitada);
    $('#btnrechazar').toggle(solicitada);
    $('#btnguardar').toggle(solicitada);
    $('#btneliminar').toggle(e !== 'ANULADA');

    bloquearCampos(!solicitada);
}


/* =========================================================================
   APROBAR Y RECHAZAR

   El procedimiento comprueba que quien responde no sea el duenio de la
   licencia. Si lo es, devuelve "No podes responder tu propia licencia" y
   eso es lo que se muestra: el mensaje ya esta escrito para leerse.
   ========================================================================= */
function responder(aprobar) {
    var codigo = $.trim(String($('#codigo_licencia').val() || ''));
    if (codigo === '') { return; }

    Swal.fire({
        title: aprobar ? 'Aprobar la licencia' : 'Rechazar la licencia',
        input: 'text',
        inputPlaceholder: 'Comentario (opcional)',
        icon: aprobar ? 'question' : 'warning',
        showCancelButton: true,
        confirmButtonText: aprobar ? 'Sí, aprobar' : 'Sí, rechazar',
        cancelButtonText: 'No',
        target: document.getElementById('modallic')
    }).then(function (result) {
        if (!result.isConfirmed) { return; }

        $.ajax({
            url: URL_LICENCIAS + '?op=responder',
            type: 'post',
            data: {
                codigo_licencia: codigo,
                aprobar: aprobar ? '1' : '0',
                comentario: result.value || '',
                csrf: $('#li_form input[name=csrf]').val()
            },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Licencias',
                            text: (data && data.error) ? data.error : 'No se pudo responder.',
                            icon: 'error' });
                return;
            }
            $('#modallic').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Licencias',
                        text: aprobar ? 'Licencia aprobada' : 'Licencia rechazada',
                        icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo responder.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Licencias] responder fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Licencias', text: msg, icon: 'error' });
        });
    });
}

$(document).on('click', '#btnaprobar',  function (e) { e.preventDefault(); responder(true); });
$(document).on('click', '#btnrechazar', function (e) { e.preventDefault(); responder(false); });


/* =========================================================================
   ANULAR
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_licencia').val() || ''));
    if (codigo === '') { console.error('[Licencias] Anular sin codigo cargado.'); return; }

    Swal.fire({
        title: 'Anular la licencia',
        text: '¿Anular esta licencia? Queda registrada como anulada, no desaparece.',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, anular',
        cancelButtonText: 'No',
        target: document.getElementById('modallic')
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: URL_LICENCIAS + '?op=eliminar',
            type: 'post',
            /* El token tambien en la anulacion: es una escritura, y el
               servidor la rechaza sin el. */
            data: { codigo_licencia: codigo, csrf: $('#li_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Licencias',
                            text: (data && data.error) ? data.error : 'No se pudo anular.',
                            icon: 'error' });
                return;
            }
            $('#modallic').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Licencias', text: 'Licencia anulada', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo anular.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Licencias] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Licencias', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
function guardar(e){
    e.preventDefault();

    $.ajax({
        url: URL_LICENCIAS + '?op=guardar',
        type: 'POST',
        data: new FormData($('#li_form')[0]),
        contentType: false,
        processData: false,
        /* dataType json: sin esto, un fatal de PHP llega con codigo 200 y
           cuerpo HTML, jQuery lo da por bueno, y el cartel de exito sale
           igual sobre algo que no se guardo. */
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Licencias',
                        text: (data && data.error) ? data.error : 'No se pudo guardar.',
                        icon: 'error' });
            return;
        }
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        $('#modallic').modal('hide');
        Swal.fire({ title: 'Licencias', text: 'Registro confirmado', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        console.error('[Licencias] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Licencias', text: msg, icon: 'error' });
    });
}

$('#li_form').on('submit', function (e) { guardar(e); });


/* =========================================================================
   ABRIR UN REGISTRO
   ========================================================================= */
function editar(codigo_licencia){
    $('#modallic').modal('show');

    $.when(cargarCombos(),
           $.getJSON(URL_LICENCIAS + '?op=mostrar&codigo_licencia=' + encodeURIComponent(codigo_licencia)))
     .done(function (combos, respuesta) {
        var data = respuesta[0];
        if (!data || data.error) {
            Swal.fire({ title: 'Licencias',
                        text: (data && data.error) ? data.error : 'No se pudo abrir.',
                        icon: 'error' });
            return;
        }

        /* Se desbloquea ANTES de escribir: un campo deshabilitado acepta
           .val() igual, pero el reset del formulario anterior pudo dejar
           algo en un estado raro y asi se parte siempre de lo mismo. */
        bloquearCampos(false);

        $('#codigo_licencia').val(data.codigo_licencia);
        $('#codemp').val(data.codemp);
        $('#tipo').val(data.tipo);
        /* Las fechas vienen como 'AAAA-MM-DD hh:mm:ss' o 'AAAA-MM-DD'. El
           input type=date solo acepta los primeros diez caracteres; con el
           resto queda vacio y sin avisar. */
        $('#fecha_desde').val(String(data.fecha_desde || '').substring(0, 10));
        $('#fecha_hasta').val(String(data.fecha_hasta || '').substring(0, 10));
        $('#dias_habiles').val(data.dias_habiles || '');
        $('#motivo').val(data.motivo || '');

        var quien = data.respondio ? ('— ' + data.respondio) : '';
        if (data.comentario_respuesta) { quien += ': ' + data.comentario_respuesta; }
        $('#li_respondio').text(quien);

        mostrarSaldo();
        aplicarEstado(data.estado);
     })
     .fail(function () {
        console.error('[Licencias] no se pudo abrir el registro.');
        Swal.fire({ title: 'Licencias', text: 'No se pudo abrir la licencia.', icon: 'error' });
     });
}
