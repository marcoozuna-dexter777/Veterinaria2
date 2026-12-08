/* =========================================================================
   NOTAS DE REMISION

   Cuatro cosas que conviene tener presentes al leer esto:

   1. Dos clases, y mueven el stock distinto. DE_VENTA trabaja sobre las
      lineas de una venta y NO mueve stock -ya salio con la venta-.
      INDEPENDIENTE arma sus propias lineas y SI saca del deposito.

   2. Facturar una remision independiente no vuelve a descontar. Eso lo
      decide el controlador, no esta pantalla: si fuera un campo del
      formulario, alguien podria mandar una venta comun sin descontar.

   3. El IVA esta incluido en el precio, como en las ventas:
      iva = total * pct / (100 + pct).

   4. Las fechas nunca se arman con new Date('2026-09-27'): ese formato se
      interpreta como UTC y en Paraguay devuelve el dia anterior.
   ========================================================================= */
var REMI = (function () {
    'use strict';

    var API  = '../../controladores/remisiones.php';
    var APIT = '../../controladores/timbrados.php';

    var estado = {
        remisiones: [],
        venta: null,
        lineas: [],       // de la venta, o las cargadas a mano
        formas: [],
        factura: { remisiones: [], lineas: [], cabecera: null }
    };

    var NOMBRE_MOTIVO = {
        VENTA: 'Venta', TRASLADO: 'Traslado', CONSIGNACION: 'Consignación',
        DEVOLUCION: 'Devolución', REPARACION: 'Reparación', EXPOSICION: 'Exposición'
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

    function aviso(texto, clase, cual) {
        var $a = $(cual || '#rm_aviso');
        if (!texto) { $a.hide(); return; }
        $a.removeClass('alert-danger alert-warning alert-info alert-success')
          .addClass('alert-' + (clase || 'info')).html(texto).show();
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#rm_form input[name=csrf]').val(); }

    /* ---------------------------------------------------------------------
       EL LISTADO
       --------------------------------------------------------------------- */

    function listar() {
        $('#rm_pie').text('Cargando…');

        $.getJSON(API + '?op=listar', {
            estado: $('#rm_estado').val(),
            origen: $('#rm_origen').val(),
            desde:  $('#rm_desde').val(),
            hasta:  $('#rm_hasta').val(),
            texto:  $('#rm_texto').val()
        }).done(function (r) {
            if (!r || !r.success) { $('#rm_pie').text('No se pudo leer el listado.'); return; }
            estado.remisiones = r.remisiones || [];
            pintar_listado();
        }).fail(function () {
            $('#rm_pie').text('No se pudo leer el listado.');
        });
    }

    function pintar_listado() {
        var $b = $('#tabla_rm tbody').empty();
        var sinFact = 0, bultos = 0;

        if (estado.remisiones.length === 0) {
            $b.append('<tr><td colspan="11" class="text-center text-muted py-4">' +
                      'No hay remisiones con ese filtro.</td></tr>');
            $('#rm_pie').text('0 remisiones.');
            $('#k_rem').text(0); $('#k_sinfact').text(0); $('#k_bultos').text(0);
            return;
        }

        estado.remisiones.forEach(function (r) {
            var indep = r.origen === 'INDEPENDIENTE';
            var facturable = indep && !r.numero_venta &&
                             (r.estado === 'EMITIDA' || r.estado === 'ENTREGADA');

            if (facturable) { sinFact++; }
            bultos += num(r.bultos);

            var transporte = [r.transportista, r.chapa_vehiculo].filter(function (x) { return x; })
                             .map(function (x) { return esc(x); }).join(' · ');

            $b.append(
                '<tr class="' + (facturable ? 'fila-pendiente' : '') + '">' +
                '<td><b>' + esc(r.numero_remision) + '</b>' +
                  (r.numero_timbrado ? '<br><small class="text-muted">timb. ' +
                    esc(r.numero_timbrado) + '</small>' : '') + '</td>' +
                '<td>' + fecha_corta(r.fecha) +
                  (r.fecha_traslado ? '<br><small class="text-muted">sale ' +
                    fecha_corta(r.fecha_traslado) + '</small>' : '') + '</td>' +
                '<td>' + (indep ? 'Independiente' : 'De una venta') + '</td>' +
                '<td>' + esc(NOMBRE_MOTIVO[r.motivo_traslado] || r.motivo_traslado) + '</td>' +
                '<td>' + esc(r.nomclie || '—') + '</td>' +
                '<td>' + (r.numero_venta ? esc(r.numero_venta)
                      : '<span class="text-muted">—</span>') + '</td>' +
                '<td class="text-end">' + cant(r.bultos) +
                  '<br><small class="text-muted">' + esc(r.lineas) + ' líneas</small></td>' +
                '<td><small>' + (transporte || '<span class="text-muted">—</span>') + '</small></td>' +
                /* La palabra, no el color. */
                '<td><span class="' + (facturable ? 'txt-pendiente'
                      : (r.estado === 'FACTURADA' ? 'txt-ok' : '')) + '">' +
                  esc(r.estado) + '</span></td>' +
                '<td><small>' + esc(r.toca_stock) + '</small></td>' +
                '<td class="text-end">' +
                  '<button type="button" class="btn btn-sm btn-soft-primary me-1 rm-imprimir" ' +
                          'data-numero="' + esc(r.numero_remision) + '" title="Imprimir">' +
                    '<i class="ri-printer-line"></i></button>' +
                  (r.estado === 'EMITIDA'
                    ? '<button type="button" class="btn btn-sm btn-soft-success me-1 rm-entregada" ' +
                              'data-codigo="' + esc(r.codigo_remision) + '" title="Marcar entregada">' +
                        '<i class="ri-check-line"></i></button>' : '') +
                  (facturable
                    ? '<button type="button" class="btn btn-sm btn-success me-1 rm-facturar" ' +
                              'data-codigo="' + esc(r.codigo_remision) + '" ' +
                              'data-numero="' + esc(r.numero_remision) + '">Facturar</button>' : '') +
                  (r.estado === 'FACTURADA' ? '' :
                    '<button type="button" class="btn btn-sm btn-soft-danger rm-anular" ' +
                            'data-codigo="' + esc(r.codigo_remision) + '" ' +
                            'data-numero="' + esc(r.numero_remision) + '" title="Anular">' +
                      '<i class="ri-close-circle-line"></i></button>') +
                '</td></tr>'
            );
        });

        $('#rm_pie').text(estado.remisiones.length +
            (estado.remisiones.length === 1 ? ' remisión.' : ' remisiones.'));
        $('#k_rem').text(estado.remisiones.length);
        $('#k_sinfact').text(sinFact);
        $('#k_bultos').text(cant(bultos));
    }

    /* ---------------------------------------------------------------------
       EMITIR
       --------------------------------------------------------------------- */

    function nueva() {
        estado.venta = null;
        estado.lineas = [];

        $('#rm_titulo').text('Emitir nota de remisión');
        $('#rm_f_origen').val('DE_VENTA');
        $('#rm_f_motivo').val('VENTA');
        $('#rm_codigo_venta').val('');
        $('#rm_codclie').val('');
        $('#rm_venta_buscar').val('');
        $('#rm_venta_resultados').empty();
        $('#rm_f_fecha').val(hoy_iso());
        $('#rm_f_traslado').val(hoy_iso());
        $('#rm_almacen').val('');
        $('#rm_prod_buscar').val('').prop('disabled', true);
        $('#rm_prod_resultados').empty();
        $('#rm_partida, #rm_llegada, #rm_transportista, #rm_ruc, #rm_chapa, ' +
          '#rm_conductor, #rm_doc_conductor, #rm_observacion').val('');
        $('#rm_ficha').hide().empty();
        aviso('');

        cargar_timbrados();
        ajustar_por_origen();

        $('#modalrm').modal('show');
    }

    function cargar_timbrados() {
        $.getJSON(APIT + '?op=activos', { tipo: 'NOTA_REMISION' }).done(function (r) {
            var $s = $('#rm_timbrado').html('<option value="">—</option>');
            if (!r || !r.success || !r.timbrados || r.timbrados.length === 0) {
                aviso('No hay un timbrado activo de nota de remisión. Cargalo en Configuración &gt; Timbrados antes de emitir.', 'warning');
                return;
            }
            r.timbrados.forEach(function (t) {
                $s.append('<option value="' + esc(t.codigo_timbrado) + '">' + esc(t.punto) + '</option>');
            });
            if (r.timbrados.length === 1) { $s.val(r.timbrados[0].codigo_timbrado); }
        });
    }

    function ajustar_por_origen() {
        var indep = $('#rm_f_origen').val() === 'INDEPENDIENTE';

        $('#rm_bloque_venta').toggle(!indep);
        $('#rm_bloque_indep').toggle(indep);

        /* Las columnas que solo tienen sentido en cada caso. */
        $('#rm_th_check, #rm_th_vendido, #rm_th_falta').toggle(!indep);
        $('#rm_th_quitar').toggle(indep);

        $('#rm_f_motivo').val(indep ? 'TRASLADO' : 'VENTA');

        estado.lineas = [];
        estado.venta = null;
        $('#rm_codigo_venta').val('');
        $('#rm_codclie').val('');
        $('#rm_ficha').hide();

        pintar_lineas();
    }

    var timerVenta = null, timerProd = null;

    function buscar_ventas() {
        var q = $('#rm_venta_buscar').val();
        if (!q || q.length < 2) { $('#rm_venta_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_ventas', { q: q }).done(function (r) {
            var $c = $('#rm_venta_resultados').empty();
            if (!r || !r.success || !r.ventas || r.ventas.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.ventas.forEach(function (v) {
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(v.numero_venta) + '</b> · ' + fecha_corta(v.fecha) +
                          ' · <b>' + fmt(v.total) + '</b><br><small>' + esc(v.nomclie || '') + '</small>')
                    .on('click', function () { elegir_venta(v.numero_venta); })
                    .appendTo($c);
            });
        });
    }

    function elegir_venta(numero) {
        $('#rm_venta_resultados').empty();

        $.getJSON(API + '?op=datos_venta', { numero_venta: numero }).done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo leer la venta.'); return; }

            estado.venta = r.venta;
            estado.lineas = (r.lineas || []).map(function (l) {
                return $.extend({}, l, { elegida: false, cantidad_rem: '' });
            });

            $('#rm_codigo_venta').val(r.venta.codigo_venta);
            $('#rm_codclie').val(r.venta.codclie);
            $('#rm_venta_buscar').val(r.venta.numero_venta + ' — ' + (r.venta.nomclie || ''));

            /* La direccion de llegada, propuesta del domicilio del cliente:
               es lo que se escribe nueve de cada diez veces. */
            if (!$('#rm_llegada').val() && r.venta.direclie) { $('#rm_llegada').val(r.venta.direclie); }

            pintar_ficha(r.remisiones || []);
            pintar_lineas();

            if (parseInt(r.venta.anulada, 10) === 1) {
                aviso('Esa venta está anulada: no se le puede emitir una remisión.', 'danger');
            } else {
                aviso('');
            }
        }).fail(function () { error('No se pudo leer la venta.'); });
    }

    function pintar_ficha(remisiones) {
        var v = estado.venta;
        if (!v) { $('#rm_ficha').hide(); return; }

        var html =
            '<div class="dato"><small>Venta</small><b>' + esc(v.numero_venta) + '</b></div>' +
            '<div class="dato"><small>Fecha</small>' + fecha_corta(v.fecha) + '</div>' +
            '<div class="dato"><small>Cliente</small>' + esc(v.nomclie || '—') + '</div>' +
            '<div class="dato"><small>Documento</small>' + esc(v.documento || '—') + '</div>' +
            '<div class="dato"><small>Depósito</small>' + esc(v.deposito || '—') + '</div>' +
            '<div class="dato"><small>Total</small><b>' + fmt(v.total) + '</b></div>';

        if (remisiones.length > 0) {
            html += '<div class="mt-2 pista">Remisiones que ya tiene: ' +
                    remisiones.map(function (x) {
                        return esc(x.numero_remision) + ' (' + esc(x.estado) + ')';
                    }).join(' · ') + '</div>';
        }

        $('#rm_ficha').html(html).show();
    }

    function buscar_productos() {
        var q = $('#rm_prod_buscar').val();
        if (!q || q.length < 2) { $('#rm_prod_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_productos', {
            q: q, codigo_almacen: $('#rm_almacen').val()
        }).done(function (r) {
            var $c = $('#rm_prod_resultados').empty();
            if (!r || !r.success || !r.productos || r.productos.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.productos.forEach(function (p) {
                var hay = num(p.stock);
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(p.nombre) + '</b><br><small>hay ' + cant(hay) + ' ' +
                          esc(p.unidad || '') + ' · precio ' + fmt(p.precio) +
                          (hay <= 0 ? ' — <b>SIN STOCK</b>' : '') + '</small>')
                    .on('click', function () { agregar_producto(p); })
                    .appendTo($c);
            });
        });
    }

    function agregar_producto(p) {
        $('#rm_prod_resultados').empty();
        $('#rm_prod_buscar').val('');

        leer_lineas();

        /* Un producto una sola vez: el SP lo rechaza y ademas leer dos lineas
           del mismo producto en el papel no se entiende. */
        var ya = false;
        estado.lineas.forEach(function (l) {
            if (String(l.codigo_producto) === String(p.codigo_producto)) { ya = true; }
        });
        if (ya) {
            aviso('Ese producto ya está en la lista: cambiale la cantidad.', 'warning');
            return;
        }

        estado.lineas.push({
            codigo_producto: p.codigo_producto,
            producto: p.nombre,
            nombre_unidad: p.unidad,
            precio_unitario: p.precio,
            porcentaje_impuesto: p.porcentaje_impuesto,
            stock: p.stock,
            cantidad_rem: 1,
            elegida: true
        });

        aviso('');
        pintar_lineas();
    }

    function pintar_lineas() {
        var indep = $('#rm_f_origen').val() === 'INDEPENDIENTE';
        var $b = $('#tabla_rm_det tbody').empty();

        if (!indep && !estado.venta) {
            $b.append('<tr><td colspan="7" class="text-center text-muted py-3">' +
                      'Buscá la venta para ver sus líneas.</td></tr>');
            $('#rm_pie_det').text('');
            return;
        }

        if (estado.lineas.length === 0) {
            $b.append('<tr><td colspan="7" class="text-center text-muted py-3">' +
                      (indep ? 'Elegí el depósito y agregá productos.' : 'Esa venta no tiene líneas.') +
                      '</td></tr>');
            $('#rm_pie_det').text('');
            return;
        }

        estado.lineas.forEach(function (l, i) {
            if (indep) {
                $b.append('<tr data-i="' + i + '">' +
                    '<td style="display:none"></td>' +
                    '<td>' + esc(l.producto) +
                      (l.nombre_unidad ? ' <small class="text-muted">' + esc(l.nombre_unidad) + '</small>' : '') +
                      '<br><small class="text-muted">hay ' + cant(l.stock) + '</small></td>' +
                    '<td style="display:none"></td>' +
                    '<td style="display:none"></td>' +
                    '<td class="text-end"><input type="text" class="form-control form-control-sm num l-cant" ' +
                      'value="' + esc(l.cantidad_rem) + '"></td>' +
                    '<td class="text-end"><input type="text" class="form-control form-control-sm num l-precio" ' +
                      'value="' + esc(l.precio_unitario) + '"></td>' +
                    '<td class="text-center"><button type="button" class="btn btn-sm btn-soft-danger l-quitar">' +
                      '<i class="ri-delete-bin-line"></i></button></td></tr>');
            } else {
                var falta = num(l.remisible);
                var sinSaldo = falta <= 0;

                $b.append('<tr data-i="' + i + '" class="' + (sinSaldo ? 'text-muted' : '') + '">' +
                    '<td><input type="checkbox" class="form-check-input l-check"' +
                      (sinSaldo ? ' disabled' : '') + '></td>' +
                    '<td>' + esc(l.producto) +
                      (l.nombre_unidad ? ' <small class="text-muted">' + esc(l.nombre_unidad) + '</small>' : '') + '</td>' +
                    '<td class="text-end">' + cant(l.cantidad) + '</td>' +
                    '<td class="text-end">' + (sinSaldo
                          ? '<span class="txt-pendiente">ya remitido</span>' : cant(falta)) + '</td>' +
                    '<td class="text-end"><input type="text" class="form-control form-control-sm num l-cant" ' +
                      'value="' + esc(l.cantidad_rem) + '"' + (sinSaldo ? ' disabled' : '') + '></td>' +
                    '<td class="text-end">' + fmt(l.precio_unitario) + '</td>' +
                    '<td style="display:none"></td></tr>');
            }
        });

        var bultos = 0;
        estado.lineas.forEach(function (l) { bultos += num(l.cantidad_rem); });
        $('#rm_pie_det').text(estado.lineas.length +
            (estado.lineas.length === 1 ? ' línea.' : ' líneas.'));
    }

    function leer_lineas() {
        var indep = $('#rm_f_origen').val() === 'INDEPENDIENTE';

        $('#tabla_rm_det tbody tr').each(function () {
            var $t = $(this);
            var i = parseInt($t.data('i'), 10);
            if (isNaN(i) || !estado.lineas[i]) { return; }

            estado.lineas[i].cantidad_rem = $.trim($t.find('.l-cant').val() || '');
            if (indep) {
                estado.lineas[i].precio_unitario = $.trim($t.find('.l-precio').val() || '');
                estado.lineas[i].elegida = true;
            } else {
                estado.lineas[i].elegida = $t.find('.l-check').is(':checked');
            }
        });
    }

    function guardar() {
        var indep = $('#rm_f_origen').val() === 'INDEPENDIENTE';
        leer_lineas();

        var lineas = [];
        var excede = false;

        if (indep) {
            if (!$('#rm_almacen').val()) {
                aviso('Elegí el depósito del que sale la mercadería.', 'danger');
                return;
            }
            estado.lineas.forEach(function (l) {
                var q = num(l.cantidad_rem);
                if (q <= 0) { return; }
                lineas.push({ codigo_producto: l.codigo_producto, cantidad: q,
                              precio_unitario: num(l.precio_unitario) });
            });
        } else {
            if (!$('#rm_codigo_venta').val()) {
                aviso('Buscá la venta que se remite.', 'danger');
                return;
            }
            estado.lineas.forEach(function (l) {
                if (!l.elegida) { return; }
                var q = num(l.cantidad_rem);
                if (q <= 0) { return; }
                if (q > num(l.remisible)) { excede = true; return; }
                lineas.push({ codigo_detalle_venta: l.codigo_detalle_venta, cantidad: q });
            });
        }

        if (excede) {
            aviso('Hay líneas que remiten más de lo que queda por remitir.', 'danger');
            return;
        }
        if (lineas.length === 0) {
            aviso(indep ? 'Agregá al menos un producto con cantidad.'
                        : 'Marcá al menos una línea y ponele la cantidad.', 'danger');
            return;
        }

        var $btn = $('#rm_btn_guardar').prop('disabled', true).text('Emitiendo…');

        $.post(API + '?op=guardar', {
            csrf: csrf(),
            origen: $('#rm_f_origen').val(),
            motivo_traslado: $('#rm_f_motivo').val(),
            codigo_venta: $('#rm_codigo_venta').val(),
            codclie: $('#rm_codclie').val(),
            codigo_almacen: indep ? $('#rm_almacen').val() : '',
            codigo_timbrado: $('#rm_timbrado').val(),
            fecha: $('#rm_f_fecha').val(),
            fecha_traslado: $('#rm_f_traslado').val(),
            direccion_partida: $('#rm_partida').val(),
            direccion_llegada: $('#rm_llegada').val(),
            transportista: $('#rm_transportista').val(),
            ruc_transportista: $('#rm_ruc').val(),
            chapa_vehiculo: $('#rm_chapa').val(),
            conductor: $('#rm_conductor').val(),
            documento_conductor: $('#rm_doc_conductor').val(),
            observacion: $('#rm_observacion').val(),
            lineas: JSON.stringify(lineas)
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { aviso((r && r.error) || 'No se pudo emitir.', 'danger'); return; }
            $('#modalrm').modal('hide');
            listar();
            imprimir(r.remision.numero_remision);
        })
        .fail(function (x) {
            var m = 'No se pudo emitir la remisión.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            aviso(m, 'danger');
        })
        .always(function () { $btn.prop('disabled', false).text('Emitir e imprimir'); });
    }

    function imprimir(numero) {
        window.open('imprimir.php?numero=' + encodeURIComponent(numero), '_blank');
    }

    /* ---------------------------------------------------------------------
       ESTADO Y ANULACION
       --------------------------------------------------------------------- */

    function marcar_entregada(codigo) {
        $.post(API + '?op=estado', { csrf: csrf(), codigo_remision: codigo, estado: 'ENTREGADA' },
               null, 'json')
        .done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo cambiar el estado.'); return; }
            listar();
        })
        .fail(function () { error('No se pudo cambiar el estado.'); });
    }

    function anular(codigo, numero) {
        function hacer(motivo) {
            $.post(API + '?op=anular', { csrf: csrf(), codigo_remision: codigo, motivo: motivo },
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
                text: 'Si era independiente, la mercadería vuelve al depósito. Si salió de una venta, el stock no se toca: ya había salido con la venta.',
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
       FACTURAR  -  ver la nota 2 del encabezado
       --------------------------------------------------------------------- */

    function abrir_facturacion(codigo, numero) {
        var rem = null;
        for (var i = 0; i < estado.remisiones.length; i++) {
            if (String(estado.remisiones[i].codigo_remision) === String(codigo)) {
                rem = estado.remisiones[i]; break;
            }
        }
        if (!rem) { return; }

        estado.factura = { remisiones: [codigo], lineas: [], cabecera: rem };

        $('#fact_titulo').text('Facturar la remisión ' + numero);
        $('#fact_remisiones').val(JSON.stringify([codigo]));
        $('#fact_codclie').val(rem.codclie || '');
        $('#fact_almacen').val(rem.codigo_almacen || '');
        $('#fact_fecha').val(hoy_iso());
        $('#fact_referencia').val('');
        $('#fact_observacion').val('Factura de la remisión ' + numero);
        aviso('', 'info', '#fact_aviso');

        $('#fact_ficha').html(
            '<div class="dato"><small>Remisión</small><b>' + esc(numero) + '</b></div>' +
            '<div class="dato"><small>Fecha</small>' + fecha_corta(rem.fecha) + '</div>' +
            '<div class="dato"><small>Cliente</small>' + esc(rem.nomclie || '—') + '</div>' +
            '<div class="dato"><small>Depósito</small>' + esc(rem.deposito || '—') + '</div>' +
            '<div class="dato"><small>Bultos</small>' + cant(rem.bultos) + '</div>'
        );

        /* Sin cliente no se puede facturar, pero eso no tiene por que ser un
           callejon sin salida: se ofrece elegirlo aca mismo. */
        $('#fact_cli_buscar').val('');
        $('#fact_cli_resultados').empty();

        if (!rem.codclie) {
            aviso('Esa remision se emitio sin cliente. Elegi abajo a quien se le factura.',
                  'warning', '#fact_aviso');
            $('#fact_cliente_caja').show();
        } else {
            $('#fact_cliente_caja').hide();
        }

        cargar_formas();

        $.getJSON(API + '?op=lineas', { remisiones: JSON.stringify([codigo]) })
        .done(function (r) {
            if (!r || !r.success) { error('No se pudieron leer las líneas.'); return; }
            estado.factura.lineas = (r.lineas || []).map(function (l) {
                return $.extend({}, l, { descuento: '' });
            });
            pintar_factura();
            $('#modalfact').modal('show');
        })
        .fail(function () { error('No se pudieron leer las líneas de la remisión.'); });
    }

    function cargar_formas() {
        if (estado.formas.length > 0) { pintar_formas(); return; }

        $.getJSON(API + '?op=formas').done(function (r) {
            if (!r || !r.success) { return; }
            estado.formas = r.formas || [];
            pintar_formas();
        });
    }

    function pintar_formas() {
        var $s = $('#fact_tipo_cobro').html('<option value="">Elegí…</option>');
        estado.formas.forEach(function (f) {
            $s.append('<option value="' + esc(f.codigo_tipo_cobro) + '">' +
                      esc(f.nombre_tipo_cobro) + '</option>');
        });
        /* EFECTIVO viene primero desde la consulta: se elige solo. */
        if (estado.formas.length > 0) { $s.val(estado.formas[0].codigo_tipo_cobro); }
    }

    function pintar_factura() {
        var $b = $('#tabla_fact tbody').empty();

        if (estado.factura.lineas.length === 0) {
            $b.append('<tr><td colspan="6" class="text-center text-muted py-3">' +
                      'Esa remisión no tiene líneas.</td></tr>');
            $('#fact_pie').text('');
            totales_factura();
            return;
        }

        estado.factura.lineas.forEach(function (l, i) {
            $b.append('<tr data-i="' + i + '">' +
                '<td>' + esc(l.producto) +
                  (l.nombre_unidad ? ' <small class="text-muted">' + esc(l.nombre_unidad) + '</small>' : '') + '</td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm num f-cant" ' +
                  'value="' + esc(l.cantidad) + '"></td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm num f-precio" ' +
                  'value="' + esc(l.precio_unitario) + '"></td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm num f-desc" ' +
                  'value=""></td>' +
                '<td>' + (num(l.porcentaje_impuesto) > 0
                      ? fmt(l.porcentaje_impuesto, 0) + '%' : 'Exento') + '</td>' +
                '<td class="text-end f-importe">0</td></tr>');
        });

        $('#fact_pie').text(estado.factura.lineas.length +
            (estado.factura.lineas.length === 1 ? ' línea.' : ' líneas.') +
            ' Las cantidades y los precios se pueden corregir: se factura lo que llegó bien.');

        totales_factura();
    }

    function totales_factura() {
        var total = 0, iva = 0, exento = 0;

        $('#tabla_fact tbody tr').each(function () {
            var $t = $(this);
            var i = parseInt($t.data('i'), 10);
            if (isNaN(i) || !estado.factura.lineas[i]) { return; }

            var q = num($t.find('.f-cant').val());
            var p = num($t.find('.f-precio').val());
            var d = num($t.find('.f-desc').val());
            var imp = Math.round((q * p - d) * 100) / 100;
            if (imp < 0) { imp = 0; }

            $t.find('.f-importe').text(fmt(imp));

            var pct = num(estado.factura.lineas[i].porcentaje_impuesto);
            total += imp;
            if (pct > 0) { iva += Math.round(imp * pct / (100 + pct) * 100) / 100; }
            else { exento += imp; }
        });

        $('#fact_t_exento').text(fmt(exento));
        $('#fact_t_iva').text(fmt(iva));
        $('#fact_t_total').text(fmt(total));

        return total;
    }

    function facturar() {
        var total = totales_factura();

        if (!$('#fact_codclie').val()) {
            aviso('Falta el cliente al que se le factura: elegilo arriba.', 'danger', '#fact_aviso');
            $('#fact_cliente_caja').show();
            $('#fact_cli_buscar').trigger('focus');
            return;
        }
        if (!$('#fact_tipo_cobro').val()) {
            aviso('Elegí la forma de cobro.', 'danger', '#fact_aviso');
            return;
        }
        if (total <= 0) {
            aviso('El total tiene que ser mayor que cero.', 'danger', '#fact_aviso');
            return;
        }

        var lineas = [];
        $('#tabla_fact tbody tr').each(function () {
            var $t = $(this);
            var i = parseInt($t.data('i'), 10);
            if (isNaN(i) || !estado.factura.lineas[i]) { return; }

            var q = num($t.find('.f-cant').val());
            var p = num($t.find('.f-precio').val());
            if (q <= 0) { return; }

            lineas.push({
                codigo_producto: estado.factura.lineas[i].codigo_producto,
                cantidad: q,
                precio_unitario: p,
                descuento: num($t.find('.f-desc').val())
            });
        });

        if (lineas.length === 0) {
            aviso('Ninguna línea tiene cantidad.', 'danger', '#fact_aviso');
            return;
        }

        /* La venta se cobra entera en el acto: un solo pago por el total, que
           es lo que el SP exige. */
        var pagos = [{
            codigo_tipo_cobro: $('#fact_tipo_cobro').val(),
            importe: total,
            referencia: $('#fact_referencia').val()
        }];

        var $btn = $('#fact_btn_guardar').prop('disabled', true).text('Facturando…');

        $.post(API + '?op=facturar', {
            csrf: csrf(),
            codclie: $('#fact_codclie').val(),
            codigo_almacen: $('#fact_almacen').val(),
            fecha: $('#fact_fecha').val(),
            observacion: $('#fact_observacion').val(),
            lineas: JSON.stringify(lineas),
            pagos: JSON.stringify(pagos),
            remisiones: $('#fact_remisiones').val()
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) {
                aviso((r && r.error) || 'No se pudo facturar.', 'danger', '#fact_aviso');
                return;
            }
            $('#modalfact').modal('hide');
            listar();

            if (window.Swal) {
                Swal.fire({
                    icon: 'success',
                    title: 'Venta ' + (r.venta ? r.venta.numero_venta : '') + ' registrada',
                    html: 'La remisión quedó <b>FACTURADA</b>. No se descontó stock: la mercadería ya había salido.'
                });
            }
        })
        .fail(function (x) {
            var m = 'No se pudo facturar.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            aviso(m, 'danger', '#fact_aviso');
        })
        .always(function () { $btn.prop('disabled', false).text('Facturar'); });
    }

    /* ---------------------------------------------------------------------
       ARRANQUE
       --------------------------------------------------------------------- */

    function init() {
        $('#rm_ver').on('click', listar);
        $('#rm_nueva').on('click', nueva);
        $('#rm_estado, #rm_origen, #rm_desde, #rm_hasta').on('change', listar);
        $('#rm_texto').on('keyup', function (e) { if (e.which === 13) { listar(); } });

        $('#tabla_rm').on('click', '.rm-imprimir', function () { imprimir($(this).data('numero')); });
        $('#tabla_rm').on('click', '.rm-entregada', function () { marcar_entregada($(this).data('codigo')); });
        $('#tabla_rm').on('click', '.rm-anular', function () {
            anular($(this).data('codigo'), $(this).data('numero'));
        });
        $('#tabla_rm').on('click', '.rm-facturar', function () {
            abrir_facturacion($(this).data('codigo'), $(this).data('numero'));
        });

        $('#rm_f_origen').on('change', ajustar_por_origen);

        /* BUSCADOR DE CLIENTE DEL DIALOGO DE FACTURAR

           Usa el mismo endpoint que el punto de venta. Se espera a que deje
           de tipear, igual que los otros buscadores del modulo. */
        var tCliFact = null;

        $('#fact_cli_buscar').on('keyup', function () {
            var texto = $.trim($(this).val());
            clearTimeout(tCliFact);
            $('#fact_codclie').val('');

            if (texto.length < 2) { $('#fact_cli_resultados').empty(); return; }

            tCliFact = setTimeout(function () {
                $.getJSON('../../controladores/clientes.php?op=buscar_texto', { q: texto })
                .done(function (d) {
                    var $r = $('#fact_cli_resultados').empty();
                    if (!d || !d.success || !d.clientes || !d.clientes.length) {
                        $r.append('<div class="list-group-item small text-muted">Sin resultados.</div>');
                        return;
                    }
                    d.clientes.forEach(function (c) {
                        $r.append('<button type="button" ' +
                            'class="list-group-item list-group-item-action py-1 small fact-cli" ' +
                            'data-id="' + esc(c.codclie) + '" data-nombre="' + esc(c.nomclie) + '">' +
                            esc(c.nomclie) + '<span class="text-muted">' +
                            (c.documento ? ' \u00b7 ' + esc(c.documento) : '') +
                            (c.telclie ? ' \u00b7 ' + esc(c.telclie) : '') +
                            '</span></button>');
                    });
                })
                .fail(function () {
                    $('#fact_cli_resultados').html(
                        '<div class="list-group-item small text-danger">No se pudieron buscar los clientes.</div>');
                });
            }, 300);
        });

        $(document).on('click', '#fact_cli_resultados .fact-cli', function () {
            $('#fact_codclie').val($(this).data('id'));
            $('#fact_cli_buscar').val($(this).data('nombre'));
            $('#fact_cli_resultados').empty();
            aviso('', 'info', '#fact_aviso');
        });

        $('#rm_venta_buscar').on('keyup', function () {
            clearTimeout(timerVenta);
            timerVenta = setTimeout(buscar_ventas, 250);
        });

        /* Sin deposito no hay producto que buscar. */
        $('#rm_almacen').on('change', function () {
            var hay = $(this).val() !== '';
            $('#rm_prod_buscar').prop('disabled', !hay)
                .attr('placeholder', hay ? 'Nombre, SKU o código de barras…'
                                         : 'Elegí primero el depósito…');
            if (!hay) { $('#rm_prod_buscar').val(''); $('#rm_prod_resultados').empty(); }
        });

        $('#rm_prod_buscar').on('keyup', function () {
            clearTimeout(timerProd);
            timerProd = setTimeout(buscar_productos, 250);
        });

        $('#tabla_rm_det').on('input', '.l-cant', function () {
            if ($.trim($(this).val()) !== '') {
                $(this).closest('tr').find('.l-check').prop('checked', true);
            }
        });

        $('#tabla_rm_det').on('click', '.l-quitar', function () {
            var i = parseInt($(this).closest('tr').data('i'), 10);
            /* Se leen las lineas ANTES de sacar la fila: si no, se pierde lo
               que el usuario escribio en las demas. */
            leer_lineas();
            estado.lineas.splice(i, 1);
            pintar_lineas();
        });

        $('#rm_btn_guardar').on('click', guardar);

        $('#tabla_fact').on('input', '.f-cant, .f-precio, .f-desc', totales_factura);
        $('#fact_btn_guardar').on('click', facturar);

        listar();
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { REMI.init(); });
