/* =========================================================================
   NOTAS DE CREDITO Y DE DEBITO A CLIENTES

   Cuatro cosas que conviene tener presentes al leer esto:

   1. El MOTIVO decide la forma del formulario. DEVOLUCION trabaja sobre las
      lineas de la venta; los demas motivos son conceptos con importe. No son
      dos pantallas: es la misma con un bloque u otro.

   2. Los totales que se muestran son una VISTA PREVIA. Los que valen los
      calcula GuardarNotaVenta, igual que en el punto de venta: confiar en los
      totales del navegador es dejar que cualquiera cambie el importe desde el
      inspector.

   3. El IVA esta INCLUIDO en el precio, como en las ventas:
      iva = total * pct / (100 + pct).

   4. Las fechas nunca se arman con new Date('2026-09-27'): ese formato se
      interpreta como UTC y en Paraguay devuelve el dia anterior.
   ========================================================================= */
var NOTAV = (function () {
    'use strict';

    var API  = '../../controladores/notas_venta.php';
    var APIT = '../../controladores/timbrados.php';

    var estado = {
        notas: [],
        venta: null,
        lineas: [],       // las lineas de la venta elegida
        conceptos: []      // los conceptos cargados a mano
    };

    var MOTIVOS = {
        CREDITO: [['DEVOLUCION','Devolución de mercadería'],
                  ['DESCUENTO','Descuento posterior'],
                  ['ERROR','Error de facturación'],
                  ['ANULACION','Anulación de la venta']],
        DEBITO:  [['INTERES','Intereses'],
                  ['GASTO','Gastos'],
                  ['AJUSTE_PRECIO','Ajuste de precio'],
                  ['ERROR','Error de facturación']]
    };

    var NOMBRE_MOTIVO = {
        DEVOLUCION: 'Devolución', DESCUENTO: 'Descuento', ERROR: 'Error',
        ANULACION: 'Anulación', INTERES: 'Interés', GASTO: 'Gasto',
        AJUSTE_PRECIO: 'Ajuste de precio'
    };

    /* ---------------------------------------------------------------------
       HERRAMIENTAS
       --------------------------------------------------------------------- */

    function esc(v) {
        if (v === null || v === undefined) { return ''; }
        return String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;')
                        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    function num(v) {
        if (v === null || v === undefined) { return 0; }
        var s = String(v).trim().replace(/\s/g, '');
        if (s === '') { return 0; }
        /* Miles con punto y decimales con coma: '1.234,5' -> 1234.5 */
        if (s.indexOf(',') !== -1 && s.indexOf('.') !== -1) { s = s.replace(/\./g, ''); }
        s = s.replace(',', '.');
        var n = parseFloat(s);
        return isNaN(n) ? 0 : n;
    }

    function fmt(v, dec) {
        var n = num(v);
        dec = dec === undefined ? 0 : dec;
        var p = n.toFixed(dec).split('.');
        p[0] = p[0].replace(/\B(?=(\d{3})+(?!\d))/g, '.');
        return p.length > 1 ? p[0] + ',' + p[1] : p[0];
    }

    function cant(v) {
        var n = num(v);
        return n === Math.floor(n) ? fmt(n, 0) : fmt(n, 2);
    }

    /* Ver la nota 4 del encabezado. */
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

    function aviso(texto, clase) {
        var $a = $('#nv_aviso');
        if (!texto) { $a.hide(); return; }
        $a.removeClass('alert-danger alert-warning alert-info alert-success')
          .addClass('alert-' + (clase || 'info')).html(texto).show();
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#nv_form input[name=csrf]').val(); }

    /* ---------------------------------------------------------------------
       EL LISTADO
       --------------------------------------------------------------------- */

    function listar() {
        $('#nv_pie').text('Cargando…');

        $.getJSON(API + '?op=listar', {
            clase:  $('#nv_clase').val(),
            motivo: $('#nv_motivo').val(),
            desde:  $('#nv_desde').val(),
            hasta:  $('#nv_hasta').val(),
            texto:  $('#nv_texto').val()
        }).done(function (r) {
            if (!r || !r.success) { $('#nv_pie').text('No se pudo leer el listado.'); return; }
            estado.notas = r.notas || [];
            pintar_listado();
        }).fail(function () {
            $('#nv_pie').text('No se pudo leer el listado.');
        });
    }

    function pintar_listado() {
        var $b = $('#tabla_nv tbody').empty();
        var tc = 0, td = 0;

        if (estado.notas.length === 0) {
            $b.append('<tr><td colspan="9" class="text-center text-muted py-4">' +
                      'No hay notas con ese filtro.</td></tr>');
            $('#nv_pie').text('0 notas.');
            $('#k_notas').text(0); $('#k_credito').text(0); $('#k_debito').text(0);
            return;
        }

        estado.notas.forEach(function (n) {
            var credito = n.clase === 'CREDITO';
            if (credito) { tc += num(n.total); } else { td += num(n.total); }

            $b.append(
                '<tr class="' + (credito ? 'fila-credito' : '') + '">' +
                '<td><b>' + esc(n.numero_nota) + '</b>' +
                  (n.numero_timbrado ? '<br><small class="text-muted">timb. ' +
                    esc(n.numero_timbrado) + '</small>' : '') + '</td>' +
                /* La palabra, no el color. */
                '<td><span class="' + (credito ? 'txt-credito' : 'txt-debito') + '">' +
                  (credito ? 'CRÉDITO' : 'DÉBITO') + '</span></td>' +
                '<td>' + esc(NOMBRE_MOTIVO[n.motivo] || n.motivo) + '</td>' +
                '<td>' + fecha_corta(n.fecha) + '</td>' +
                '<td>' + esc(n.nomclie || '—') +
                  (n.documento ? '<br><small class="text-muted">' + esc(n.documento) + '</small>' : '') + '</td>' +
                '<td>' + (n.numero_venta
                      ? esc(n.numero_venta) + '<br><small class="text-muted">' +
                        fecha_corta(n.fecha_venta) + '</small>'
                      : '<span class="text-muted">sin venta</span>') + '</td>' +
                '<td class="text-end"><b>' + fmt(n.total) + '</b>' +
                  (num(n.total_iva) > 0 ? '<br><small class="text-muted">IVA ' +
                    fmt(n.total_iva) + '</small>' : '') + '</td>' +
                '<td><small>' + esc(n.toca_stock) + '</small></td>' +
                '<td class="text-end">' +
                  '<button type="button" class="btn btn-sm btn-soft-primary me-1 nv-imprimir" ' +
                          'data-numero="' + esc(n.numero_nota) + '" title="Imprimir">' +
                    '<i class="ri-printer-line"></i></button>' +
                  '<button type="button" class="btn btn-sm btn-soft-danger nv-anular" ' +
                          'data-codigo="' + esc(n.codigo_nota) + '" ' +
                          'data-numero="' + esc(n.numero_nota) + '" title="Anular">' +
                    '<i class="ri-close-circle-line"></i></button>' +
                '</td></tr>'
            );
        });

        $('#nv_pie').text(estado.notas.length + (estado.notas.length === 1 ? ' nota.' : ' notas.'));
        $('#k_notas').text(estado.notas.length);
        $('#k_credito').text(fmt(tc));
        $('#k_debito').text(fmt(td));
    }

    /* ---------------------------------------------------------------------
       EL MODAL
       --------------------------------------------------------------------- */

    function nueva() {
        estado.venta = null;
        estado.lineas = [];
        estado.conceptos = [];

        $('#nv_titulo').text('Emitir nota');
        $('#nv_f_clase').val('CREDITO');
        $('#nv_codigo_venta').val('');
        $('#nv_codclie').val('');
        $('#nv_venta_buscar').val('');
        $('#nv_venta_resultados').empty();
        $('#nv_f_fecha').val(hoy_iso());
        $('#nv_almacen').val('');
        $('#nv_observacion').val('');
        $('#nv_ficha').hide().empty();
        aviso('');

        motivos_de_clase();
        ajustar_por_motivo();
        totales();

        $('#modalnv').modal('show');
    }

    /* Los motivos dependen de la clase: un interes no es una nota de credito
       y una devolucion no es una de debito. */
    function motivos_de_clase() {
        var clase = $('#nv_f_clase').val();
        var $s = $('#nv_f_motivo').empty();
        (MOTIVOS[clase] || []).forEach(function (m) {
            $s.append('<option value="' + m[0] + '">' + m[1] + '</option>');
        });
        cargar_timbrados(clase);
    }

    function cargar_timbrados(clase) {
        var tipo = clase === 'CREDITO' ? 'NOTA_CREDITO' : 'NOTA_DEBITO';

        $.getJSON(APIT + '?op=activos', { tipo: tipo }).done(function (r) {
            var $s = $('#nv_timbrado').html('<option value="">—</option>');
            if (!r || !r.success || !r.timbrados || r.timbrados.length === 0) {
                aviso('No hay un timbrado activo de ' +
                      (clase === 'CREDITO' ? 'nota de crédito' : 'nota de débito') +
                      '. Cargalo en Configuración &gt; Timbrados antes de emitir.', 'warning');
                return;
            }
            r.timbrados.forEach(function (t) {
                $s.append('<option value="' + esc(t.codigo_timbrado) + '">' + esc(t.punto) + '</option>');
            });
            /* Con un solo punto se elige solo: es lo normal. */
            if (r.timbrados.length === 1) { $s.val(r.timbrados[0].codigo_timbrado); }
        });
    }

    function ajustar_por_motivo() {
        var m = $('#nv_f_motivo').val();
        var esDev = m === 'DEVOLUCION';

        $('#nv_bloque_devolucion').toggle(esDev);
        $('#nv_bloque_conceptos').toggle(!esDev);

        if (!esDev && estado.conceptos.length === 0) { agregar_concepto(); }
        if (esDev) { pintar_lineas(); } else { pintar_conceptos(); }
        totales();
    }

    /* ---------------------------------------------------------------------
       BUSCAR LA VENTA
       --------------------------------------------------------------------- */

    var timerVenta = null;

    function buscar_ventas() {
        var q = $('#nv_venta_buscar').val();
        if (!q || q.length < 2) { $('#nv_venta_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_ventas', { q: q }).done(function (r) {
            var $c = $('#nv_venta_resultados').empty();
            if (!r || !r.success || !r.ventas || r.ventas.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.ventas.forEach(function (v) {
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(v.numero_venta) + '</b> · ' + fecha_corta(v.fecha) +
                          ' · <b>' + fmt(v.total) + '</b><br><small>' + esc(v.nomclie || '') +
                          (num(v.ya_acreditado) > 0
                             ? ' · ya acreditado ' + fmt(v.ya_acreditado) : '') + '</small>')
                    .on('click', function () { elegir_venta(v.numero_venta); })
                    .appendTo($c);
            });
        });
    }

    function elegir_venta(numero) {
        $('#nv_venta_resultados').empty();

        $.getJSON(API + '?op=datos_venta', { numero_venta: numero }).done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo leer la venta.'); return; }

            estado.venta  = r.venta;
            estado.lineas = (r.lineas || []).map(function (l) {
                return $.extend({}, l, { elegida: false, devuelve: '' });
            });

            $('#nv_codigo_venta').val(r.venta.codigo_venta);
            $('#nv_codclie').val(r.venta.codclie);
            $('#nv_venta_buscar').val(r.venta.numero_venta + ' — ' + (r.venta.nomclie || ''));

            pintar_ficha(r.notas || []);
            pintar_lineas();
            totales();

            if (parseInt(r.venta.anulada, 10) === 1) {
                aviso('Esa venta está anulada: no se le puede emitir una nota.', 'danger');
            } else if (num(r.venta.acreditable) <= 0) {
                aviso('Esa venta ya está acreditada por completo.', 'warning');
            } else {
                aviso('');
            }
        }).fail(function () { error('No se pudo leer la venta.'); });
    }

    function pintar_ficha(notas) {
        var v = estado.venta;
        if (!v) { $('#nv_ficha').hide(); return; }

        var html =
            '<div class="dato"><small>Venta</small><b>' + esc(v.numero_venta) + '</b></div>' +
            '<div class="dato"><small>Fecha</small>' + fecha_corta(v.fecha) + '</div>' +
            '<div class="dato"><small>Cliente</small>' + esc(v.nomclie || '—') + '</div>' +
            '<div class="dato"><small>Documento</small>' + esc(v.documento || '—') + '</div>' +
            '<div class="dato"><small>Depósito</small>' + esc(v.deposito || '—') + '</div>' +
            '<div class="dato"><small>Total</small><b>' + fmt(v.total) + '</b></div>' +
            '<div class="dato"><small>Ya acreditado</small>' + fmt(v.ya_acreditado) + '</div>' +
            '<div class="dato"><small>Se puede acreditar</small><b>' + fmt(v.acreditable) + '</b></div>';

        if (notas.length > 0) {
            html += '<div class="mt-2 pista">Notas que ya tiene: ' +
                    notas.map(function (n) {
                        return esc(n.numero_nota) + ' (' + esc(NOMBRE_MOTIVO[n.motivo] || n.motivo) +
                               ' ' + fmt(n.total) + ')';
                    }).join(' · ') + '</div>';
        }

        $('#nv_ficha').html(html).show();
    }

    /* ---------------------------------------------------------------------
       LAS LINEAS DE LA DEVOLUCION
       --------------------------------------------------------------------- */

    function pintar_lineas() {
        var $b = $('#tabla_nv_dev tbody').empty();

        if (!estado.venta) {
            $b.append('<tr><td colspan="7" class="text-center text-muted py-3">' +
                      'Buscá la venta para ver sus líneas.</td></tr>');
            $('#nv_pie_dev').text('');
            return;
        }

        if (estado.lineas.length === 0) {
            $b.append('<tr><td colspan="7" class="text-center text-muted py-3">' +
                      'Esa venta no tiene líneas.</td></tr>');
            return;
        }

        estado.lineas.forEach(function (l, i) {
            var dev = num(l.devoluble);
            var sinSaldo = dev <= 0;

            $b.append(
                '<tr data-i="' + i + '" class="' + (sinSaldo ? 'text-muted' : '') + '">' +
                '<td><input type="checkbox" class="form-check-input l-check"' +
                  (l.elegida ? ' checked' : '') + (sinSaldo ? ' disabled' : '') + '></td>' +
                '<td>' + esc(l.producto) +
                  (l.nombre_unidad ? ' <small class="text-muted">' + esc(l.nombre_unidad) + '</small>' : '') +
                  (parseInt(l.gestiona_stock, 10) === 1 ? '' :
                    '<br><small class="text-muted">servicio: no vuelve al depósito</small>') + '</td>' +
                '<td class="text-end">' + cant(l.cantidad) + '</td>' +
                '<td class="text-end">' + (sinSaldo
                      ? '<span class="txt-credito">ya devuelto</span>' : cant(dev)) + '</td>' +
                '<td class="text-end">' + fmt(l.precio_unitario) + '</td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm num l-dev" ' +
                  'value="' + esc(l.devuelve) + '"' + (sinSaldo ? ' disabled' : '') + '></td>' +
                '<td class="text-end l-importe">0</td>' +
                '</tr>'
            );
        });

        recalcular_lineas();
    }

    function leer_lineas() {
        $('#tabla_nv_dev tbody tr').each(function () {
            var $t = $(this);
            var i = parseInt($t.data('i'), 10);
            if (isNaN(i) || !estado.lineas[i]) { return; }
            estado.lineas[i].elegida  = $t.find('.l-check').is(':checked');
            estado.lineas[i].devuelve = $.trim($t.find('.l-dev').val() || '');
        });
    }

    function recalcular_lineas() {
        $('#tabla_nv_dev tbody tr').each(function () {
            var $t = $(this);
            var i = parseInt($t.data('i'), 10);
            if (isNaN(i) || !estado.lineas[i]) { return; }

            var l = estado.lineas[i];
            var q = num($t.find('.l-dev').val());
            var tope = num(l.devoluble);

            /* Avisar en la fila, no al guardar: el error se ve donde esta. */
            if (q > tope) {
                $t.find('.l-dev').addClass('is-invalid');
            } else {
                $t.find('.l-dev').removeClass('is-invalid');
            }

            $t.find('.l-importe').text(fmt(q * num(l.precio_unitario)));
        });
    }

    /* ---------------------------------------------------------------------
       LOS CONCEPTOS
       --------------------------------------------------------------------- */

    function agregar_concepto() {
        estado.conceptos.push({ descripcion: '', importe: '', porcentaje_impuesto: '10' });
        pintar_conceptos();
    }

    function pintar_conceptos() {
        var $b = $('#tabla_nv_con tbody').empty();

        estado.conceptos.forEach(function (c, i) {
            $b.append('<tr data-i="' + i + '">' +
                '<td><input type="text" class="form-control form-control-sm c-desc" maxlength="200" ' +
                    'value="' + esc(c.descripcion) + '" placeholder="Descuento por acuerdo"></td>' +
                '<td><input type="text" class="form-control form-control-sm num c-imp" ' +
                    'value="' + esc(c.importe) + '"></td>' +
                '<td><select class="form-select form-select-sm c-iva">' +
                    '<option value="10"' + (String(c.porcentaje_impuesto) === '10' ? ' selected' : '') + '>10%</option>' +
                    '<option value="5"'  + (String(c.porcentaje_impuesto) === '5'  ? ' selected' : '') + '>5%</option>' +
                    '<option value="0"'  + (String(c.porcentaje_impuesto) === '0'  ? ' selected' : '') + '>Exento</option>' +
                  '</select></td>' +
                '<td class="text-center"><button type="button" class="btn btn-sm btn-soft-danger c-quitar">' +
                    '<i class="ri-delete-bin-line"></i></button></td></tr>');
        });

        $('#nv_pie_con').text(estado.conceptos.length === 0
            ? 'Todavía no cargaste nada.'
            : estado.conceptos.length + (estado.conceptos.length === 1 ? ' concepto.' : ' conceptos.'));
    }

    function leer_conceptos() {
        var salida = [];
        $('#tabla_nv_con tbody tr').each(function () {
            var $t = $(this);
            salida.push({
                descripcion: $.trim($t.find('.c-desc').val() || ''),
                importe: $.trim($t.find('.c-imp').val() || ''),
                porcentaje_impuesto: $t.find('.c-iva').val()
            });
        });
        estado.conceptos = salida;
        return salida;
    }

    /* ---------------------------------------------------------------------
       LOS TOTALES  -  vista previa; ver la nota 2 del encabezado
       --------------------------------------------------------------------- */

    function totales() {
        var esDev = $('#nv_f_motivo').val() === 'DEVOLUCION';
        var total = 0, iva = 0, exento = 0;

        if (esDev) {
            $('#tabla_nv_dev tbody tr').each(function () {
                var $t = $(this);
                if (!$t.find('.l-check').is(':checked')) { return; }
                var i = parseInt($t.data('i'), 10);
                if (isNaN(i) || !estado.lineas[i]) { return; }

                var l = estado.lineas[i];
                var q = num($t.find('.l-dev').val());
                if (q <= 0) { return; }

                var imp = Math.round(q * num(l.precio_unitario) * 100) / 100;
                var pct = num(l.porcentaje_impuesto);

                total += imp;
                if (pct > 0) { iva += Math.round(imp * pct / (100 + pct) * 100) / 100; }
                else { exento += imp; }
            });
        } else {
            $('#tabla_nv_con tbody tr').each(function () {
                var $t = $(this);
                var imp = num($t.find('.c-imp').val());
                if (imp <= 0) { return; }
                var pct = num($t.find('.c-iva').val());

                total += imp;
                if (pct > 0) { iva += Math.round(imp * pct / (100 + pct) * 100) / 100; }
                else { exento += imp; }
            });
        }

        $('#nv_t_exento').text(fmt(exento));
        $('#nv_t_iva').text(fmt(iva));
        $('#nv_t_total').text(fmt(total));
    }

    /* ---------------------------------------------------------------------
       EMITIR
       --------------------------------------------------------------------- */

    function guardar() {
        var clase  = $('#nv_f_clase').val();
        var motivo = $('#nv_f_motivo').val();
        var esDev  = motivo === 'DEVOLUCION';
        var lineas = [];

        if (esDev) {
            if (!$('#nv_codigo_venta').val()) {
                aviso('Una devolución tiene que decir de qué venta es.', 'danger');
                return;
            }

            leer_lineas();
            var excede = false;

            estado.lineas.forEach(function (l) {
                if (!l.elegida) { return; }
                var q = num(l.devuelve);
                if (q <= 0) { return; }
                if (q > num(l.devoluble)) { excede = true; return; }
                lineas.push({ codigo_detalle_venta: l.codigo_detalle_venta, cantidad: q });
            });

            if (excede) {
                aviso('Hay líneas que devuelven más de lo que se puede: mirá las marcadas en rojo.', 'danger');
                return;
            }
            if (lineas.length === 0) {
                aviso('Marcá al menos una línea y ponele cuánto se devuelve.', 'danger');
                return;
            }
        } else {
            leer_conceptos().forEach(function (c) {
                if (c.descripcion === '' || num(c.importe) <= 0) { return; }
                lineas.push({
                    descripcion: c.descripcion,
                    importe: num(c.importe),
                    porcentaje_impuesto: num(c.porcentaje_impuesto)
                });
            });

            if (lineas.length === 0) {
                aviso('Cargá al menos un concepto con descripción e importe.', 'danger');
                return;
            }
        }

        var $btn = $('#nv_btn_guardar').prop('disabled', true).text('Emitiendo…');

        $.post(API + '?op=guardar', {
            csrf: csrf(),
            clase: clase,
            motivo: motivo,
            codclie: $('#nv_codclie').val(),
            codigo_venta: $('#nv_codigo_venta').val(),
            codigo_almacen: esDev ? $('#nv_almacen').val() : '',
            codigo_timbrado: $('#nv_timbrado').val(),
            fecha: $('#nv_f_fecha').val(),
            observacion: $('#nv_observacion').val(),
            lineas: JSON.stringify(lineas)
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { aviso((r && r.error) || 'No se pudo emitir la nota.', 'danger'); return; }
            $('#modalnv').modal('hide');
            listar();

            /* La nota YA ESTA EMITIDA aca: lo unico que puede faltar es el
               numero para imprimir. Antes se llamaba a imprimir() derecho y
               se abria imprimir.php?numero=undefined, una pestaña que decia
               "NOTA NO ENCONTRADA": parecia que la nota no se habia emitido,
               cuando estaba en la grilla.

               Si el numero no vino, se avisa y listo. La nota esta en la
               lista y su boton de imprimir funciona. */
            var numero = r.nota && r.nota.numero_nota;
            if (numero) {
                imprimir(numero);
            } else if (window.Swal) {
                /* Swal y no aviso(): #nv_aviso vive DENTRO del modal, que
                   se acaba de cerrar dos lineas mas arriba, asi que el
                   cartel no se veria. */
                Swal.fire({
                    icon: 'warning',
                    title: 'La nota se emitió',
                    text: 'No se pudo abrir la impresión automática. Imprimila '
                        + 'con el botón de la lista.'
                });
            }
        })
        .fail(function (x) {
            var m = 'No se pudo emitir la nota.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            aviso(m, 'danger');
        })
        .always(function () { $btn.prop('disabled', false).text('Emitir e imprimir'); });
    }

    function imprimir(numero) {
        window.open('imprimir.php?numero=' + encodeURIComponent(numero), '_blank');
    }

    function anular(codigo, numero) {
        function hacer(motivo) {
            $.post(API + '?op=anular', { csrf: csrf(), codigo_nota: codigo, motivo: motivo },
                   null, 'json')
            .done(function (r) {
                if (!r || !r.success) { error((r && r.error) || 'No se pudo anular.'); return; }
                listar();
            })
            .fail(function (x) {
                var m = 'No se pudo anular.';
                try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
                error(m);
            });
        }

        if (window.Swal) {
            Swal.fire({
                title: 'Anular ' + numero + '?',
                text: 'Si había devuelto mercadería, esa mercadería vuelve a salir del depósito.',
                input: 'text',
                inputPlaceholder: 'Por qué se anula (opcional)',
                icon: 'warning',
                showCancelButton: true,
                confirmButtonText: 'Anular',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(res.value || ''); } });
        } else if (confirm('Anular ' + numero + '?')) {
            hacer('');
        }
    }

    /* ---------------------------------------------------------------------
       ARRANQUE
       --------------------------------------------------------------------- */

    function init() {
        $('#nv_ver').on('click', listar);
        $('#nv_nueva').on('click', nueva);
        $('#nv_clase, #nv_motivo, #nv_desde, #nv_hasta').on('change', listar);
        $('#nv_texto').on('keyup', function (e) { if (e.which === 13) { listar(); } });

        $('#tabla_nv').on('click', '.nv-imprimir', function () { imprimir($(this).data('numero')); });
        $('#tabla_nv').on('click', '.nv-anular', function () {
            anular($(this).data('codigo'), $(this).data('numero'));
        });

        $('#nv_f_clase').on('change', function () {
            motivos_de_clase();
            ajustar_por_motivo();
        });
        $('#nv_f_motivo').on('change', ajustar_por_motivo);

        $('#nv_venta_buscar').on('keyup', function () {
            clearTimeout(timerVenta);
            timerVenta = setTimeout(buscar_ventas, 250);
        });

        $('#tabla_nv_dev').on('input', '.l-dev', function () {
            /* Poner una cantidad es decir "quiero esta": marcarla sola evita
               el clic de mas y la linea que se olvida. */
            if ($.trim($(this).val()) !== '') {
                $(this).closest('tr').find('.l-check').prop('checked', true);
            }
            recalcular_lineas();
            totales();
        });
        $('#tabla_nv_dev').on('change', '.l-check', totales);

        $('#nv_btn_concepto').on('click', function () {
            leer_conceptos();
            agregar_concepto();
        });
        $('#tabla_nv_con').on('click', '.c-quitar', function () {
            var i = parseInt($(this).closest('tr').data('i'), 10);
            /* Se leen los conceptos ANTES de sacar la fila: si no, se pierde
               lo que el usuario escribio en los demas. */
            leer_conceptos();
            estado.conceptos.splice(i, 1);
            pintar_conceptos();
            totales();
        });
        $('#tabla_nv_con').on('input change', '.c-imp, .c-iva', totales);

        $('#nv_btn_guardar').on('click', guardar);

        listar();
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { NOTAV.init(); });
