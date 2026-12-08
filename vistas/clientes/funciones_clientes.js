/* =========================================================================
   CLIENTES - JS del modulo

   Alta, edicion y baja logica de los duenos. El modal muestra tambien las
   mascotas del cliente, porque es lo primero que se pregunta en el
   mostrador y porque explica por que a veces no se puede dar de baja.

   Las reglas de verdad -documento unico, no dar de baja con mascotas
   activas- estan en los procedimientos. Lo que se controla aca es para
   avisar antes del viaje, no para reemplazarlos.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, SweetAlert2,
   Listar.js, Filtro.js y el HTML de formulario_clientes.php.
   ========================================================================= */

var URL_CLI = '../../controladores/clientes.php';

var CONFIG_LISTADO_CLIENTES = {
    tableId: '#tabla_datos',
    ajaxUrl: URL_CLI + '?op=listar',
    exportTitle: 'Clientes',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass: 'cliente-link',
    linkDataAttr: 'codclie'
};

function attrCli(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}

function txtCli(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function fechaCli(valor, conHora) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + (conHora && m[4] ? ' ' + m[4] + ':' + m[5] : '');
}

function csrfCli() { return $('#cli_form input[name=csrf]').val(); }

/* SweetAlert colgado DENTRO del modal: el atrapa-foco de Bootstrap le roba
   el foco a todo lo que este fuera, y un prompt afuera no deja escribir. */
function swalEnModalCli(opciones) {
    var modal = document.getElementById('modalcli');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return Swal.fire(conf);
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

    initTablaDatos(CONFIG_LISTADO_CLIENTES);
});

function recargarListadoClientes() {
    if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
        initTablaDatos(CONFIG_LISTADO_CLIENTES);
        return;
    }
    $('#tabla_datos').DataTable().ajax.reload(null, false);
}

$(document).on('hidden.bs.modal', '#modalcli', recargarListadoClientes);


/* =========================================================================
   ABRIR EL MODAL
   ========================================================================= */
function limpiarFormCli() {
    $('#codclie').val('');
    $('#nomclie, #telclie, #telclie2, #mailclie, #direclie, #cli_observacion').val('');
    $('#ruc, #dv, #razon_social').val('');
    $('#codciu, #tipo_documento, #condicion_iva').val('');
    estadoPorDefecto('#codesta');
    aplicarTipoDocumento();
    $('#cli_aviso').hide().removeClass('alert-danger alert-warning alert-info');
    $('#cli_bloque_mascotas, #cli_auditoria').hide();
    $('#tabla_cli_mascotas tbody').empty();
}

$(document).on('click', '#btnnuevo', function () {
    limpiarFormCli();
    $('#cli_titulo').text('Nuevo cliente');
    $('#cli_btn_eliminar').hide();
    $('#cli_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', false);
    $('#cli_btn_guardar').show();
    $('#modalcli').modal('show');
    setTimeout(function () { $('#nomclie').trigger('focus'); }, 300);
});

$(document).on('click', '#tabla_datos .cliente-link', function (e) {
    e.preventDefault();
    var codigo = $.trim(String($(this).data('id') || ''));
    if (!codigo || codigo === 'undefined') { return; }
    abrirCliente(codigo);
});

function abrirCliente(codclie) {
    $.ajax({ url: URL_CLI + '?op=buscar', type: 'POST', dataType: 'json',
             data: { codclie: codclie } })
    .done(function (d) {
        if (!d || d.error) {
            Swal.fire({ title: 'Cliente', text: (d && d.error) || 'No se pudo abrir el cliente.', icon: 'error' });
            return;
        }
        pintarCliente(d);
        $('#modalcli').modal('show');
    })
    .fail(function (xhr) {
        console.error('[Clientes] buscar:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Cliente', text: 'No se pudo abrir el cliente.', icon: 'error' });
    });
}

function pintarCliente(d) {
    limpiarFormCli();

    $('#codclie').val(d.codclie);
    $('#cli_titulo').text('Cliente ' + (d.nomclie || ''));

    $('#nomclie').val(d.nomclie || '');

    /* Los datos fiscales. El tipo se pone ANTES del resto y despues se llama
       a aplicarTipoDocumento(): si se hiciera al revés, la función
       deshabilitaría el DV y le borraría el valor que acabamos de poner. */
    $('#tipo_documento').val(d.tipo_documento || '');
    $('#ruc').val(d.ruc || '');
    $('#dv').val(d.dv === null || d.dv === undefined ? '' : d.dv);
    $('#razon_social').val(d.razon_social || '');
    $('#condicion_iva').val(d.condicion_iva || '');
    aplicarTipoDocumento(true);
    $('#telclie').val(d.telclie || '');
    $('#telclie2').val(d.telclie2 || '');
    $('#mailclie').val(d.mailclie || '');
    $('#direclie').val(d.direclie || '');
    $('#cli_observacion').val(d.observacion || '');
    $('#codciu').val(d.codciu || '');
    $('#codesta').val(d.codesta || '');

    /* Un cliente dado de baja se puede MIRAR pero no tocar: dejar editarlo
       seria prometer algo que el procedimiento no acepta. */
    var baja = !!d.dado_de_baja;
    $('#cli_form').find('input, select, textarea').not('[name=csrf]').prop('disabled', baja);
    $('#cli_btn_guardar').toggle(!baja);
    $('#cli_btn_eliminar').toggle(!baja);

    if (baja) {
        $('#cli_aviso').addClass('alert-danger').show().html(
            'Este cliente está <b>dado de baja</b> desde el ' + fechaCli(d.fecha_baja, true) +
            '. Se muestra solo para consulta.');
    }

    /* Las mascotas */
    var m = d.mascotas || [];
    $('#cli_bloque_mascotas').show();
    $('#cli_cant_mascotas').text(m.length);

    var $tb = $('#tabla_cli_mascotas tbody').empty();
    if (!m.length) {
        $tb.append('<tr><td colspan="6" class="text-muted">Este cliente todavía no tiene mascotas cargadas.</td></tr>');
    }
    m.forEach(function (x) {
        $tb.append('<tr>' +
            '<td>' + txtCli(x.nommasc) +
                (Number(x.fallecida) === 1 ? ' <span class="badge bg-dark">falleció</span>' : '') + '</td>' +
            '<td>' + txtCli(x.nombre_especie || '—') + '</td>' +
            '<td>' + txtCli(x.nombre_raza || '—') + '</td>' +
            '<td>' + (x.sexo === 'M' ? 'Macho' : (x.sexo === 'H' ? 'Hembra' : '—')) + '</td>' +
            '<td>' + fechaCli(x.FechaNacimiento) + '</td>' +
            '<td><a href="../mascotas/?codmasc=' + attrCli(x.codmasc) + '" class="btn btn-sm btn-link p-0">ver ficha</a></td>' +
            '</tr>');
    });

    /* Auditoria */
    $('#cli_auditoria').show();
    $('#cli_k_alta').text(fechaCli(d.fecha_alta, true) + (d.creado_por ? ' · ' + d.creado_por : ''));
    $('#cli_k_mod').text(d.fecha_modificacion
        ? fechaCli(d.fecha_modificacion, true) + (d.modificado_por ? ' · ' + d.modificado_por : '')
        : 'sin modificaciones');
}


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#cli_btn_guardar', function () {

    var nombre = $.trim($('#nomclie').val());
    if (nombre === '') {
        swalEnModalCli({ title: 'Falta el nombre', text: 'El nombre del cliente es obligatorio.', icon: 'warning' })
            .then(function () { $('#nomclie').trigger('focus'); });
        return;
    }

    /* Los datos fiscales se revisan ACA, antes de salir. El controlador y el
       procedimiento los revisan igual -tienen que cerrar si alguien le pega
       al endpoint de frente- pero avisar en la pantalla sin ir y volver es
       mejor para quien esta cargando. */
    var problema = revisarDatosFiscales();
    if (problema) {
        swalEnModalCli({ title: 'Revisá el documento', text: problema, icon: 'warning' })
            .then(function () { $('#ruc').trigger('focus'); });
        return;
    }

    var $b = $(this).prop('disabled', true);
    var esAlta = $.trim($('#codclie').val()) === '';

    $.ajax({
        url: URL_CLI + '?op=guardar', type: 'POST', dataType: 'json',
        data: {
            csrf:        csrfCli(),
            codclie:     $('#codclie').val(),
            nomclie:     nombre,
            tipo_documento: $('#tipo_documento').val(),
            ruc:            $('#ruc').val(),
            dv:             $('#dv').val(),
            razon_social:   $('#razon_social').val(),
            condicion_iva:  $('#condicion_iva').val(),
            telclie:     $('#telclie').val(),
            telclie2:    $('#telclie2').val(),
            mailclie:    $('#mailclie').val(),
            direclie:    $('#direclie').val(),
            codciu:      $('#codciu').val(),
            codesta:     $('#codesta').val(),
            observacion: $('#cli_observacion').val()
        }
    })
    .done(function (d) {
        if (!d || !d.success) {
            swalEnModalCli({ title: 'No se pudo guardar', text: (d && d.error) || 'No se pudo guardar el cliente.', icon: 'error' });
            return;
        }
        swalEnModalCli({
            title: esAlta ? 'Cliente creado' : 'Cliente guardado',
            text: d.nomclie || '',
            icon: 'success', timer: 1800, showConfirmButton: false
        }).then(function () {
            /* Despues de un alta se reabre el cliente ya creado: asi queda a
               mano para cargarle la mascota, que es lo que sigue siempre. */
            abrirCliente(d.codclie);
        });
    })
    .fail(function (xhr) {
        console.error('[Clientes] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar el cliente.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        swalEnModalCli({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   BAJA LOGICA
   ========================================================================= */
$(document).on('click', '#cli_btn_eliminar', function () {
    var codclie = $.trim($('#codclie').val());
    if (codclie === '') { return; }

    swalEnModalCli({
        title: '¿Dar de baja el cliente?',
        text: 'Deja de aparecer en el listado. No se borra: sus datos y su historia se conservan.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Sí, dar de baja', cancelButtonText: 'No',
        confirmButtonColor: '#dc2626'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_CLI + '?op=eliminar', type: 'POST', dataType: 'json',
                 data: { csrf: csrfCli(), codclie: codclie } })
        .done(function (d) {
            if (!d || !d.success) {
                swalEnModalCli({ title: 'No se pudo dar de baja', text: (d && d.error) || 'No se pudo.', icon: 'error' });
                return;
            }
            swalEnModalCli({ title: 'Cliente dado de baja', icon: 'success', timer: 1600, showConfirmButton: false })
                .then(function () { $('#modalcli').modal('hide'); });
        })
        .fail(function (xhr) {
            console.error('[Clientes] eliminar:', xhr.status, xhr.responseText);
            var m = 'No se pudo dar de baja el cliente.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            swalEnModalCli({ title: 'No se pudo dar de baja', text: m, icon: 'error' });
        });
    });
});

/* =========================================================================
   EL DIGITO VERIFICADOR DEL RUC

   Modulo 11 de la DNIT: cada digito por un factor de 2 a 11 empezando por la
   DERECHA, se suman los productos, resto de dividir por 11; si el resto es
   mayor que 1 el DV es 11 menos el resto, y si es 0 o 1 el DV es 0. Los RUC
   viejos que terminan en letra reemplazan la letra por su codigo ASCII.

   La misma regla esta en tres lugares a proposito: aca para calcularlo solo
   mientras se escribe, en controladores/clientes.php para el mensaje de
   error, y en dbo.DigitoVerificadorRUC para cerrar la puerta de la base. Si
   hay que ajustarla, hay que ajustar los tres.

   NO ESTA PROBADA CONTRA UN RUC REAL de este sistema: los ocho RUC cargados
   en Proveedores son de prueba y ninguno trae digito. Si un RUC de verdad no
   pasa, es la regla la que hay que corregir, no el RUC del cliente.
   ========================================================================= */
function digitoVerificadorRUC(base) {
    var limpio = '';
    base = String(base || '');

    for (var i = 0; i < base.length; i++) {
        var ch = base.charAt(i);
        if (ch >= '0' && ch <= '9') {
            limpio += ch;
        } else if (/[a-zA-Z]/.test(ch)) {
            limpio += String(ch.toUpperCase().charCodeAt(0));
        }
        /* Puntos, guiones y espacios se descartan. */
    }

    if (limpio === '') { return null; }

    var suma = 0, factor = 2;
    for (var j = limpio.length - 1; j >= 0; j--) {
        suma += parseInt(limpio.charAt(j), 10) * factor;
        factor++;
        if (factor > 11) { factor = 2; }
    }

    var resto = suma % 11;
    return resto > 1 ? 11 - resto : 0;
}

/* Habilita y deshabilita segun el tipo elegido, y explica por que.

   El parametro conservar sirve para cuando se esta PINTANDO un cliente que
   ya existe: ahi no hay que borrarle nada, solo acomodar que esta habilitado.
   Sin eso, abrir un cliente con RUC le vaciaba el DV en pantalla y parecia
   que no se habia guardado. */
function aplicarTipoDocumento(conservar) {
    var tipo = $('#tipo_documento').val() || '';

    var pideNumero = (tipo === 'RUC' || tipo === 'CI' || tipo === 'PAS');
    var pideDV     = (tipo === 'RUC');

    $('#ruc').prop('disabled', !pideNumero && tipo !== '');
    $('#dv').prop('disabled', !pideDV);

    if (!conservar) {
        if (!pideNumero) { $('#ruc').val(''); }
        if (!pideDV)     { $('#dv').val(''); }
    }

    $('#dv_ayuda').text(
        pideDV ? 'Se calcula solo al escribir el RUC.' :
        tipo === 'CI'  ? 'Una cédula no lleva dígito verificador.' :
        tipo === 'PAS' ? 'Un pasaporte no lleva dígito verificador.' :
        tipo === 'SIN' ? 'Sin documento: no va número ni dígito.' :
                         'Solo para RUC.');

    $('#ruc_ayuda').text(
        tipo === 'SIN' ? 'Marcado como sin documento.' :
                         'No se puede repetir entre clientes activos.');
}

$(document).on('change', '#tipo_documento', function () { aplicarTipoDocumento(false); });

/* El DV se calcula mientras se escribe el RUC, pero NO se bloquea el campo:
   si algun RUC viejo no sigue la regla, tiene que poder cargarse a mano. Lo
   que se hace es avisar cuando no coincide, no impedirlo desde aca -eso lo
   decide el controlador-. */
$(document).on('input', '#ruc', function () {
    if ($('#tipo_documento').val() !== 'RUC') { return; }
    var esperado = digitoVerificadorRUC($(this).val());
    if (esperado !== null) {
        $('#dv').val(esperado);
        $('#dv_ayuda').text('Calculado: ' + esperado + '.');
    }
});

$(document).on('input', '#dv', function () {
    if ($('#tipo_documento').val() !== 'RUC') { return; }
    var esperado = digitoVerificadorRUC($('#ruc').val());
    if (esperado === null) { return; }
    var puesto = $.trim($(this).val());
    $('#dv_ayuda').text(
        puesto === String(esperado)
            ? 'Coincide con el RUC.'
            : 'Para ese RUC el dígito es ' + esperado + '.');
});

/* Devuelve el texto del problema, o null si esta todo bien. Es el mismo
   juego de reglas que el controlador y el procedimiento. */
function revisarDatosFiscales() {
    var tipo = $('#tipo_documento').val() || '';
    var ruc  = $.trim($('#ruc').val()).replace(/[.\- ]/g, '');
    var dv   = $.trim($('#dv').val());

    if (tipo === '') { return null; }   /* sin tipo no se valida nada mas */

    if ((tipo === 'RUC' || tipo === 'CI' || tipo === 'PAS') && ruc === '') {
        return 'Elegiste tipo de documento ' + tipo + ' y no cargaste el número.';
    }

    if (tipo === 'SIN' && ruc !== '') {
        return 'Marcaste «sin documento» pero cargaste un número. Elegí una de las dos cosas.';
    }

    if ((tipo === 'CI' || tipo === 'PAS') && dv !== '') {
        return 'Una cédula o pasaporte no lleva dígito verificador.';
    }

    if (tipo === 'RUC') {
        if (dv === '') { return 'Un RUC necesita su dígito verificador.'; }

        var esperado = digitoVerificadorRUC(ruc);
        if (esperado !== null && dv !== String(esperado)) {
            return 'El dígito verificador no corresponde al RUC ' + ruc
                 + '. Para ese número el dígito es ' + esperado + '.';
        }
    }

    return null;
}
