/* =========================================================================
   MASCOTAS - JS del modulo

   Alta, edicion y baja logica de los pacientes.

   Dos cosas que se parecen y NO son lo mismo, y por eso estan separadas en
   la pantalla:
     - FALLECIDA es un hecho del animal: la ficha se sigue viendo.
     - BAJA es para una carga equivocada: desaparece del listado.

   El combo de raza depende de la especie: al elegir especie se piden las
   razas de esa especie. Por eso raza NO esta en Catalogos.php, que sirve
   para listas fijas.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_mascotas.php.
   ========================================================================= */

var URL_MAS = '../../controladores/mascotas.php';
var URL_CLI_BUSCAR = '../../controladores/clientes.php';

var CONFIG_LISTADO_MASCOTAS = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_MAS + '?op=listar',
    exportTitle: 'Mascotas',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass: 'mascota-link',
    linkDataAttr: 'codmasc'
};

function attrMas(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

function txtMas(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function fechaMas(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function csrfMas() { return $('#mas_form input[name=csrf]').val(); }

function swalEnModalMas(opciones) {
    var modal = document.getElementById('modalmas');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return Swal.fire(conf);
}

/* 30 meses -> "2 años y 6 meses". Se muestra al lado de la fecha de
   nacimiento: el numero de meses solo no se lee de un vistazo. */
function edadEnTexto(meses) {
    if (meses === null || meses === undefined || isNaN(Number(meses))) { return ''; }
    meses = Math.max(0, Math.floor(Number(meses)));
    var a = Math.floor(meses / 12), m = meses % 12;
    if (a === 0) { return m + (m === 1 ? ' mes' : ' meses'); }
    var txt = a + (a === 1 ? ' año' : ' años');
    if (m > 0) { txt += ' y ' + m + (m === 1 ? ' mes' : ' meses'); }
    return txt;
}

/* La edad calculada en el navegador mientras se escribe la fecha. Al abrir
   una ficha manda la que calcula el servidor, que es la que vale. */
function edadDesdeFecha(iso) {
    if (!iso) { return ''; }
    var p = String(iso).split('-');
    if (p.length !== 3) { return ''; }
    var nac = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    if (isNaN(nac.getTime())) { return ''; }
    var hoy = new Date();
    if (nac > hoy) { return ''; }
    var meses = (hoy.getFullYear() - nac.getFullYear()) * 12 + (hoy.getMonth() - nac.getMonth());
    if (hoy.getDate() < nac.getDate()) { meses--; }
    return edadEnTexto(meses);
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

    initTablaDatos(CONFIG_LISTADO_MASCOTAS);

    /* Si se llego desde la ficha de un cliente (?codmasc=12), se abre esa
       mascota sola. */
    var m = window.location.search.match(/[?&]codmasc=(\d+)/);
    if (m) { abrirMascota(m[1]); }
});

function recargarListadoMascotas() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_MASCOTAS);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalmas', recargarListadoMascotas);


/* =========================================================================
   ABRIR EL MODAL
   ========================================================================= */
function limpiarFormMas() {
    $('#codmasc, #codclie').val('');
    $('#nommasc, #color, #FechaNacimiento, #peso_actual, #microchip, #mas_observacion, #fecha_fallecimiento').val('');
    $('#codigo_especie, #sexo').val('');
    $('#codigo_raza').empty().append('<option value="">Elegí primero la especie</option>').prop('disabled', true);
    $('#mas_btn_nueva_raza').prop('disabled', true);
    $('#castrado, #fallecida').prop('checked', false);
    $('#mas_bloque_fecha_fall').hide();
    $('#mas_buscar_dueno').val('');
    $('#mas_dueno_elegido').text('—');
    $('#mas_resultados').empty();
    $('#mas_edad').text('');
    $('#mas_aviso').hide().removeClass('alert-danger alert-warning alert-info alert-dark');
    $('#mas_auditoria').hide();
}

$(document).on('click', '#btnnuevo', function () {
    limpiarFormMas();
    $('#mas_titulo').text('Nueva mascota');
    $('#mas_btn_eliminar').hide();
    $('#mas_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', false);
    $('#codigo_raza, #mas_btn_nueva_raza').prop('disabled', true);
    $('#mas_btn_guardar').show();
    $('#modalmas').modal('show');
    setTimeout(function () { $('#mas_buscar_dueno').trigger('focus'); }, 300);
});

$(document).on('click', '#tabla_datos .mascota-link', function (e) {
    e.preventDefault();
    var codigo = $.trim(String($(this).data('id') || ''));
    if (!codigo || codigo === 'undefined') { return; }
    abrirMascota(codigo);
});

function abrirMascota(codmasc) {
    $.ajax({ url: URL_MAS + '?op=buscar', type: 'POST', dataType: 'json',
             data: { codmasc: codmasc } })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Mascota', text: (d && d.error) || 'No se pudo abrir la mascota.', icon: 'error' });
            return;
        }
        pintarMascota(d);
        $('#modalmas').modal('show');
    })
    .fail(function (xhr) {
        console.error('[Mascotas] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Mascota', text: 'No se pudo abrir la mascota.', icon: 'error' });
    });
}

function pintarMascota(d) {
    limpiarFormMas();

    $('#codmasc').val(d.codmasc);
    $('#mas_titulo').text(d.nommasc || 'Mascota');

    $('#nommasc').val(d.nommasc || '');
    $('#codigo_especie').val(d.codigo_especie || '');
    $('#sexo').val(d.sexo || '');
    $('#color').val(d.color || '');
    $('#FechaNacimiento').val(d.FechaNacimiento ? String(d.FechaNacimiento).substr(0, 10) : '');
    $('#peso_actual').val(d.peso_actual === null || d.peso_actual === undefined ? '' : Number(d.peso_actual));
    $('#microchip').val(d.microchip || '');
    $('#mas_observacion').val(d.observacion || '');
    $('#castrado').prop('checked', Number(d.castrado) === 1);

    /* Las razas vienen con la mascota: si se pidieran aparte, el combo
       quedaria vacio un instante y parece que se perdio el dato. */
    pintarRazas(d.razas || [], d.codigo_raza);

    /* El dueno */
    $('#codclie').val(d.codclie || '');
    $('#mas_dueno_elegido').html(d.nomclie
        ? txtMas(d.nomclie) + (d.telefono_dueno ? ' · ' + txtMas(d.telefono_dueno) : '')
        : '<span class="text-danger">sin dueño cargado</span>');

    /* Fallecida */
    var fallecio = Number(d.fallecida) === 1;
    $('#fallecida').prop('checked', fallecio);
    $('#mas_bloque_fecha_fall').toggle(fallecio);
    $('#fecha_fallecimiento').val(d.fecha_fallecimiento ? String(d.fecha_fallecimiento).substr(0, 10) : '');

    $('#mas_edad').text(d.edad_meses !== null && d.edad_meses !== undefined
        ? (fallecio ? 'Vivió ' : 'Edad: ') + edadEnTexto(d.edad_meses) : '');

    var baja = !!d.dado_de_baja;
    $('#mas_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', baja);
    $('#mas_btn_guardar').toggle(!baja);
    $('#mas_btn_eliminar').toggle(!baja);

    if (baja) {
        $('#mas_aviso').addClass('alert-danger').show().html(
            'Esta mascota está <b>dada de baja</b> desde el ' + fechaMas(d.fecha_baja, true) +
            '. Se muestra solo para consulta.');
    } else if (fallecio) {
        $('#mas_aviso').addClass('alert-dark').show().html(
            '<b>' + txtMas(d.nommasc) + '</b> falleció el ' + fechaMas(d.fecha_fallecimiento) +
            '. La ficha se conserva con toda su historia.');
    }

    $('#mas_auditoria').show();
    $('#mas_k_alta').text(fechaMas(d.fecha_alta, true) + (d.creado_por ? ' · ' + d.creado_por : ''));
    $('#mas_k_mod').text(d.fecha_modificacion
        ? fechaMas(d.fecha_modificacion, true) + (d.modificado_por ? ' · ' + d.modificado_por : '')
        : 'sin modificaciones');
}


/* =========================================================================
   ESPECIE -> RAZAS
   ========================================================================= */
function pintarRazas(razas, seleccionada) {
    var $r = $('#codigo_raza').empty();

    if (!razas || !razas.length) {
        $r.append('<option value="">Sin razas cargadas</option>');
    } else {
        $r.append('<option value="">—</option>');
        razas.forEach(function (x) {
            $r.append('<option value="' + attrMas(x.codigo_raza) + '"' +
                (String(seleccionada) === String(x.codigo_raza) ? ' selected' : '') + '>' +
                txtMas(x.nombre_raza) + '</option>');
        });
    }
    $r.prop('disabled', false);
    $('#mas_btn_nueva_raza').prop('disabled', false);
}

$(document).on('change', '#codigo_especie', function () {
    var esp = $(this).val();

    if (!esp) {
        $('#codigo_raza').empty().append('<option value="">Elegí primero la especie</option>').prop('disabled', true);
        $('#mas_btn_nueva_raza').prop('disabled', true);
        return;
    }

    $('#codigo_raza').empty().append('<option value="">Cargando…</option>').prop('disabled', true);

    $.getJSON(URL_MAS + '?op=razas', { codigo_especie: esp })
    .done(function (d) {
        if (!d || !d.success) {
            $('#codigo_raza').empty().append('<option value="">No se pudieron leer las razas</option>');
            return;
        }
        pintarRazas(d.razas, null);
    })
    .fail(function (xhr) {
        console.error('[Mascotas] razas:', xhr.status, xhr.responseText);
        $('#codigo_raza').empty().append('<option value="">No se pudieron leer las razas</option>');
    });
});

/* Alta rapida de una raza: si el animal que esta en el mostrador es de una
   raza que no esta en la lista, mandar al usuario a otra pantalla es perder
   la carga. */
$(document).on('click', '#mas_btn_nueva_raza', function () {
    var esp = $('#codigo_especie').val();
    if (!esp) { return; }

    swalEnModalMas({
        title: 'Agregar una raza',
        input: 'text',
        inputLabel: 'Nombre de la raza para ' +
                    $('#codigo_especie option:selected').text(),
        inputPlaceholder: 'Por ejemplo: BORDER COLLIE',
        showCancelButton: true,
        confirmButtonText: 'Agregar',
        cancelButtonText: 'Cancelar',
        inputValidator: function (v) {
            if (!v || $.trim(v) === '') { return 'Escribí el nombre de la raza.'; }
            return null;
        }
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_MAS + '?op=guardar_raza', type: 'POST', dataType: 'json',
                 data: { csrf: csrfMas(), codigo_especie: esp, nombre_raza: $.trim(r.value) } })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalMas({ title: 'No se pudo agregar', text: (d && d.error) || 'No se pudo agregar la raza.', icon: 'error' });
                return;
            }
            /* Se recarga el combo y se deja elegida la nueva. */
            $.getJSON(URL_MAS + '?op=razas', { codigo_especie: esp }).done(function (x) {
                if (x && x.success) { pintarRazas(x.razas, d.codigo_raza); }
            });
        })
        .fail(function (xhr) {
            console.error('[Mascotas] guardar_raza:', xhr.status, xhr.responseText);
            swalEnModalMas({ title: 'No se pudo agregar', text: 'No se pudo agregar la raza.', icon: 'error' });
        });
    });
});


/* =========================================================================
   BUSCADOR DE DUEÑO
   ========================================================================= */
var temporizadorDueno = null;

$(document).on('input', '#mas_buscar_dueno', function () {
    var texto = $.trim($(this).val());
    clearTimeout(temporizadorDueno);

    if (texto.length < 2) { $('#mas_resultados').empty(); return; }

    /* Se espera a que deje de tipear: sin esto sale una consulta por tecla. */
    temporizadorDueno = setTimeout(function () {
        $.getJSON(URL_CLI_BUSCAR + '?op=buscar_texto', { q: texto })
        .done(function (d) {
            var $r = $('#mas_resultados').empty();
            if (!d || !d.success || !d.clientes.length) {
                $r.append('<div class="list-group-item small text-muted">Sin resultados. ' +
                          'Si es un cliente nuevo, cargalo primero en Clientes.</div>');
                return;
            }
            d.clientes.forEach(function (c) {
                $r.append('<button type="button" class="list-group-item list-group-item-action py-1 small cli-item" ' +
                    'data-id="' + attrMas(c.codclie) + '" ' +
                    'data-nombre="' + attrMas(c.nomclie) + '" ' +
                    'data-tel="' + attrMas(c.telclie || '') + '">' +
                    txtMas(c.nomclie) +
                    (c.documento ? ' <span class="text-muted">· ' + txtMas(c.documento) + '</span>' : '') +
                    (c.telclie ? ' <span class="text-muted">· ' + txtMas(c.telclie) + '</span>' : '') +
                    ' <span class="badge bg-light text-dark">' + c.mascotas + ' mascota(s)</span>' +
                    '</button>');
            });
        });
    }, 300);
});

$(document).on('click', '.cli-item', function () {
    var nombre = $(this).data('nombre'), tel = $(this).data('tel');
    $('#codclie').val($(this).data('id'));
    $('#mas_dueno_elegido').text(nombre + (tel ? ' · ' + tel : ''));
    $('#mas_buscar_dueno').val('');
    $('#mas_resultados').empty();
});


/* =========================================================================
   FALLECIDA y EDAD
   ========================================================================= */
$(document).on('change', '#fallecida', function () {
    var si = $(this).is(':checked');
    $('#mas_bloque_fecha_fall').toggle(si);
    if (si && !$('#fecha_fallecimiento').val()) {
        var h = new Date();
        $('#fecha_fallecimiento').val(h.getFullYear() + '-' +
            String(h.getMonth() + 1).padStart(2, '0') + '-' + String(h.getDate()).padStart(2, '0'));
        return;
    }

    /* AL DESTILDAR HAY QUE BORRAR LA FECHA.

       Antes solo se escondia el bloque, y la fecha seguia yendo en el POST.
       Del otro lado manda la fecha: con fecha_fallecimiento cargada, la
       mascota vuelve a quedar fallecida aunque el tilde venga en 0. Efecto:
       DESTILDAR "Fallecio" no hacia absolutamente nada -se guardaba y la
       ficha volvia marcada- y no habia forma de corregirlo desde la
       pantalla. Importa porque una mascota se puede marcar fallecida sin
       querer: el egreso de una internacion cargada en el animal equivocado
       la marca sola, y marcada deja de aparecer en los avisos de vacunas, en
       silencio. */
    if (!si) { $('#fecha_fallecimiento').val(''); }
});

$(document).on('change', '#FechaNacimiento', function () {
    var t = edadDesdeFecha($(this).val());
    $('#mas_edad').text(t ? 'Edad: ' + t : '');
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#mas_btn_guardar', function () {

    var faltan = [];
    if ($.trim($('#nommasc').val()) === '') { faltan.push('el nombre'); }
    if ($.trim($('#codclie').val()) === '') { faltan.push('el dueño'); }
    if ($.trim($('#codigo_especie').val()) === '') { faltan.push('la especie'); }

    if (faltan.length) {
        swalEnModalMas({ title: 'Faltan datos', text: 'Todavía falta ' + faltan.join(', ') + '.', icon: 'warning' });
        return;
    }

    var $b = $(this).prop('disabled', true);
    var esAlta = $.trim($('#codmasc').val()) === '';

    $.ajax({
        url: URL_MAS + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:                csrfMas(),
            codmasc:             $('#codmasc').val(),
            codclie:             $('#codclie').val(),
            nommasc:             $.trim($('#nommasc').val()),
            codigo_especie:      $('#codigo_especie').val(),
            codigo_raza:         $('#codigo_raza').val(),
            sexo:                $('#sexo').val(),
            castrado:            $('#castrado').is(':checked') ? '1' : '0',
            color:               $('#color').val(),
            peso_actual:         $('#peso_actual').val(),
            microchip:           $('#microchip').val(),
            FechaNacimiento:     $('#FechaNacimiento').val(),
            fallecida:           $('#fallecida').is(':checked') ? '1' : '0',
            fecha_fallecimiento: $('#fecha_fallecimiento').val(),
            observacion:         $('#mas_observacion').val()
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalMas({ title: 'No se pudo guardar', text: (d && d.error) || 'No se pudo guardar la mascota.', icon: 'error' });
            return;
        }
        swalEnModalMas({
            title: esAlta ? 'Mascota creada' : 'Mascota guardada',
            text: d.nommasc || '',
            icon: 'success', timer: 1800, showConfirmButton: false
        }).then(function () { abrirMascota(d.codmasc); });
    })
    .fail(function (xhr) {
        console.error('[Mascotas] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar la mascota.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalMas({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   BAJA LOGICA
   ========================================================================= */
$(document).on('click', '#mas_btn_eliminar', function () {
    var codmasc = $.trim($('#codmasc').val());
    if (codmasc === '') { return; }

    swalEnModalMas({
        title: '¿Dar de baja la mascota?',
        html: 'Deja de aparecer en el listado.<br>' +
              '<span class="small text-muted">Si el animal falleció, <b>no</b> uses esto: ' +
              'marcalo como fallecido y la ficha se conserva con su historia.</span>',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, dar de baja', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_MAS + '?op=eliminar', type: 'POST', dataType: 'json',
                 data: { csrf: csrfMas(), codmasc: codmasc } })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalMas({ title: 'No se pudo dar de baja', text: (d && d.error) || 'No se pudo.', icon: 'error' });
                return;
            }
            swalEnModalMas({ title: 'Mascota dada de baja', icon: 'success', timer: 1600, showConfirmButton: false })
                .then(function () { $('#modalmas').modal('hide'); });
        })
        .fail(function (xhr) {
            console.error('[Mascotas] eliminar:', xhr.status, xhr.responseText);
            var m = 'No se pudo dar de baja la mascota.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalEnModalMas({ title: 'No se pudo dar de baja', text: m, icon: 'error' });
        });
    });
});
