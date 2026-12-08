/* =========================================================================
   TIMBRADOS

   Pantalla simple: cargar, editar y dar de baja. El numero de cada
   comprobante lo entrega la base dentro de la misma transaccion que emite la
   nota o la remision: de aca no sale ningun numero.

   El color acompana a la palabra, nunca la reemplaza: la columna SITUACION
   dice VIGENTE, POR VENCER, VENCIDO, AGOTADO, POR AGOTARSE o DE BAJA.
   ========================================================================= */
var TIMB = (function () {
    'use strict';

    var API = '../../controladores/timbrados.php';

    var estado = { timbrados: [] };

    var TIPOS = {
        FACTURA:        'Factura',
        NOTA_CREDITO:   'Nota de crédito',
        NOTA_DEBITO:    'Nota de débito',
        NOTA_REMISION:  'Nota de remisión'
    };

    function esc(v) {
        if (v === null || v === undefined) { return ''; }
        return String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;')
                        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    /* Se parte el texto, no se construye un Date: new Date('2026-09-27') se
       interpreta como UTC y en Paraguay devuelve el dia anterior. */
    function fecha_corta(v) {
        if (!v) { return ''; }
        var p = String(v).substring(0, 10).split('-');
        if (p.length !== 3) { return String(v); }
        return p[2] + '/' + p[1] + '/' + p[0];
    }

    function hoy_iso() {
        var d = new Date();
        return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) +
               '-' + ('0' + d.getDate()).slice(-2);
    }

    function tres(v, pordefecto) {
        v = String(v || '').replace(/\D/g, '');
        if (v === '' || v.length > 3) { return pordefecto; }
        while (v.length < 3) { v = '0' + v; }
        return v;
    }

    function siete(v) {
        v = String(parseInt(v, 10) || 1);
        while (v.length < 7) { v = '0' + v; }
        return v;
    }

    function aviso(texto, clase) {
        var $a = $('#timb_aviso');
        if (!texto) { $a.hide(); return; }
        $a.removeClass('alert-danger alert-warning alert-info alert-success')
          .addClass('alert-' + (clase || 'info')).html(texto).show();
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#timb_form input[name=csrf]').val(); }

    /* ---------------------------------------------------------------------
       EL LISTADO
       --------------------------------------------------------------------- */

    function listar() {
        $('#tb_pie').text('Cargando…');

        $.getJSON(API + '?op=listar', {
            tipo: $('#tb_tipo').val(),
            solo_activos: $('#tb_activos').is(':checked') ? '1' : '0'
        }).done(function (r) {
            if (!r || !r.success) { $('#tb_pie').text('No se pudieron leer los timbrados.'); return; }
            estado.timbrados = r.timbrados || [];
            pintar();
        }).fail(function () {
            $('#tb_pie').text('No se pudieron leer los timbrados.');
        });
    }

    function clases(sit) {
        if (sit === 'VENCIDO' || sit === 'AGOTADO') { return { fila: 'fila-mal',   txt: 'txt-mal' }; }
        if (sit === 'POR VENCER' || sit === 'POR AGOTARSE') { return { fila: 'fila-aviso', txt: 'txt-aviso' }; }
        if (sit === 'DE BAJA') { return { fila: '', txt: 'txt-baja' }; }
        return { fila: '', txt: 'txt-ok' };
    }

    function pintar() {
        var $b = $('#tabla_timb tbody').empty();

        if (estado.timbrados.length === 0) {
            $b.append('<tr><td colspan="9" class="text-center text-muted py-4">' +
                      'No hay timbrados cargados. Sin un timbrado activo no se puede emitir ' +
                      'ninguna nota ni remisión.</td></tr>');
            $('#tb_pie').text('0 timbrados.');
            return;
        }

        estado.timbrados.forEach(function (t) {
            var c = clases(t.situacion);
            var deBaja = t.situacion === 'DE BAJA';

            $b.append(
                '<tr class="' + c.fila + '">' +
                '<td>' + esc(TIPOS[t.tipo_comprobante] || t.tipo_comprobante) + '</td>' +
                '<td><b>' + esc(t.numero_timbrado) + '</b></td>' +
                '<td>' + esc(t.punto) + '</td>' +
                '<td><span class="tw-font-mono">' + esc(t.proximo_formateado) + '</span></td>' +
                '<td class="text-end">' + esc(t.desde_numero) + ' – ' +
                  (t.hasta_numero ? esc(t.hasta_numero) : '<span class="text-muted">sin tope</span>') + '</td>' +
                '<td class="text-end">' + (t.quedan === null || t.quedan === undefined
                      ? '<span class="text-muted">—</span>' : esc(t.quedan)) + '</td>' +
                '<td>' + fecha_corta(t.vigencia_desde) + ' – ' +
                  (t.vigencia_hasta ? fecha_corta(t.vigencia_hasta)
                                    : '<span class="text-muted">sin vencimiento</span>') + '</td>' +
                '<td><span class="' + c.txt + '">' + esc(t.situacion) + '</span></td>' +
                '<td class="text-end">' +
                  (deBaja ? '' :
                    '<button type="button" class="btn btn-sm btn-soft-primary me-1 tb-editar" ' +
                            'data-codigo="' + esc(t.codigo_timbrado) + '" title="Editar">' +
                      '<i class="ri-pencil-line"></i></button>' +
                    '<button type="button" class="btn btn-sm btn-soft-danger tb-baja" ' +
                            'data-codigo="' + esc(t.codigo_timbrado) + '" ' +
                            'data-numero="' + esc(t.numero_timbrado) + '" title="Dar de baja">' +
                      '<i class="ri-close-circle-line"></i></button>') +
                '</td></tr>'
            );
        });

        $('#tb_pie').text(estado.timbrados.length +
            (estado.timbrados.length === 1 ? ' timbrado.' : ' timbrados.'));
    }

    /* ---------------------------------------------------------------------
       EL MODAL
       --------------------------------------------------------------------- */

    function nuevo() {
        $('#timb_titulo').text('Cargar timbrado');
        $('#timb_codigo').val('');
        $('#timb_tipo').val('NOTA_CREDITO').prop('disabled', false);
        $('#timb_numero').val('');
        $('#timb_est').val('001');
        $('#timb_pto').val('001');
        $('#timb_desde').val(1);
        $('#timb_hasta').val('');
        $('#timb_proximo').val('');
        $('#timb_vdesde').val(hoy_iso());
        $('#timb_vhasta').val('');
        $('#timb_activo').prop('checked', true);
        $('#timb_observacion').val('');
        aviso('');
        muestra();
        $('#modaltimb').modal('show');
    }

    function editar(codigo) {
        var t = null;
        for (var i = 0; i < estado.timbrados.length; i++) {
            if (String(estado.timbrados[i].codigo_timbrado) === String(codigo)) {
                t = estado.timbrados[i]; break;
            }
        }
        if (!t) { return; }

        $('#timb_titulo').text('Timbrado ' + t.numero_timbrado);
        $('#timb_codigo').val(t.codigo_timbrado);
        $('#timb_tipo').val(t.tipo_comprobante);
        $('#timb_numero').val(t.numero_timbrado);
        $('#timb_est').val(t.establecimiento);
        $('#timb_pto').val(t.punto_expedicion);
        $('#timb_desde').val(t.desde_numero);
        $('#timb_hasta').val(t.hasta_numero || '');
        $('#timb_proximo').val(t.proximo_numero);
        $('#timb_vdesde').val(String(t.vigencia_desde || '').substring(0, 10));
        $('#timb_vhasta').val(String(t.vigencia_hasta || '').substring(0, 10));
        $('#timb_activo').prop('checked', parseInt(t.activo, 10) === 1);
        $('#timb_observacion').val(t.observacion || '');

        /* Si ya se emitio con este timbrado, el numero inicial del rango no
           se puede cambiar: el SP lo rechaza, y bloquearlo acá evita el
           viaje al servidor para recibir un no. */
        var emitidos = parseInt(t.proximo_numero, 10) > parseInt(t.desde_numero, 10);
        $('#timb_desde').prop('readonly', emitidos);

        aviso(emitidos
            ? 'Ya se emitió con este timbrado: el número inicial del rango no se puede cambiar, y el próximo número solo se puede mover hacia adelante.'
            : '', 'info');

        muestra();
        $('#modaltimb').modal('show');
    }

    /* La vista previa de como va a salir impreso. Es el dato que la gente
       revisa antes de guardar. */
    function muestra() {
        var est = tres($('#timb_est').val(), '001');
        var pto = tres($('#timb_pto').val(), '001');
        var num = $('#timb_proximo').val() || $('#timb_desde').val() || 1;
        $('#timb_muestra').text(est + '-' + pto + '-' + siete(num));
    }

    function guardar() {
        var numero = $.trim($('#timb_numero').val() || '');
        if (numero === '') { aviso('Falta el número de timbrado.', 'danger'); return; }
        if (!$('#timb_vdesde').val()) { aviso('Falta desde cuándo vale.', 'danger'); return; }

        var $btn = $('#timb_btn_guardar').prop('disabled', true).text('Guardando…');

        $.post(API + '?op=guardar', {
            csrf: csrf(),
            codigo_timbrado: $('#timb_codigo').val(),
            tipo_comprobante: $('#timb_tipo').val(),
            numero_timbrado: numero,
            establecimiento: tres($('#timb_est').val(), '001'),
            punto_expedicion: tres($('#timb_pto').val(), '001'),
            desde_numero: $('#timb_desde').val(),
            hasta_numero: $('#timb_hasta').val(),
            proximo_numero: $('#timb_proximo').val(),
            vigencia_desde: $('#timb_vdesde').val(),
            vigencia_hasta: $('#timb_vhasta').val(),
            activo: $('#timb_activo').is(':checked') ? '1' : '0',
            observacion: $('#timb_observacion').val()
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { aviso((r && r.error) || 'No se pudo guardar.', 'danger'); return; }
            $('#modaltimb').modal('hide');
            listar();
        })
        .fail(function (x) {
            var m = 'No se pudo guardar el timbrado.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            aviso(m, 'danger');
        })
        .always(function () { $btn.prop('disabled', false).text('Guardar'); });
    }

    function dar_de_baja(codigo, numero) {
        function hacer() {
            $.post(API + '?op=baja', { csrf: csrf(), codigo_timbrado: codigo }, null, 'json')
            .done(function (r) {
                if (!r || !r.success) { error((r && r.error) || 'No se pudo dar de baja.'); return; }
                listar();
            })
            .fail(function (x) {
                var m = 'No se pudo dar de baja.';
                try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
                error(m);
            });
        }

        if (window.Swal) {
            Swal.fire({
                title: 'Dar de baja el timbrado ' + numero + '?',
                text: 'Deja de poder emitir con él. No se borra: los comprobantes ya emitidos tienen que poder decir con qué timbrado salieron.',
                icon: 'warning',
                showCancelButton: true,
                confirmButtonText: 'Dar de baja',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(); } });
        } else if (confirm('Dar de baja el timbrado ' + numero + '?')) {
            hacer();
        }
    }

    function init() {
        $('#tb_ver').on('click', listar);
        $('#tb_nuevo').on('click', nuevo);
        $('#tb_tipo, #tb_activos').on('change', listar);

        $('#tabla_timb').on('click', '.tb-editar', function () { editar($(this).data('codigo')); });
        $('#tabla_timb').on('click', '.tb-baja', function () {
            dar_de_baja($(this).data('codigo'), $(this).data('numero'));
        });

        $('#timb_est, #timb_pto, #timb_desde, #timb_proximo').on('input change', muestra);
        $('#timb_btn_guardar').on('click', guardar);

        listar();
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { TIMB.init(); });
