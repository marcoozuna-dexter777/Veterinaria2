/* =========================================================================
   NOTAS DE CREDITO Y DE DEBITO DE PROVEEDORES

   El numero y el timbrado los pone el proveedor: esta pantalla carga lo que
   llego, no emite nada.

   Como en las notas a clientes: el MOTIVO decide la forma del formulario, los
   totales que se muestran son una vista previa -los que valen los calcula la
   base- y el IVA esta incluido en el precio.
   ========================================================================= */
var NOTAP = (function () {
    'use strict';

    var API = '../../controladores/notas_proveedor.php';

    var estado = {
        notas: [],
        proveedor: null,
        factura: null,
        productos: [],
        lotes: [],
        conceptos: []
    };

    var MOTIVOS = {
        CREDITO: [['DEVOLUCION','Devolución de mercadería'],
                  ['DESCUENTO','Descuento posterior'],
                  ['ERROR','Error de facturación'],
                  ['ANULACION','Anulación de la factura']],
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
        var $a = $('#np_aviso');
        if (!texto) { $a.hide(); return; }
        $a.removeClass('alert-danger alert-warning alert-info alert-success')
          .addClass('alert-' + (clase || 'info')).html(texto).show();
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#np_form input[name=csrf]').val(); }

    /* ---------------------------------------------------------------------
       EL LISTADO
       --------------------------------------------------------------------- */

    function listar() {
        $('#np_pie').text('Cargando…');

        $.getJSON(API + '?op=listar', {
            clase:  $('#np_clase').val(),
            motivo: $('#np_motivo').val(),
            desde:  $('#np_desde').val(),
            hasta:  $('#np_hasta').val(),
            texto:  $('#np_texto').val()
        }).done(function (r) {
            if (!r || !r.success) { $('#np_pie').text('No se pudo leer el listado.'); return; }
            estado.notas = r.notas || [];
            pintar_listado();
        }).fail(function () {
            $('#np_pie').text('No se pudo leer el listado.');
        });
    }

    function pintar_listado() {
        var $b = $('#tabla_np tbody').empty();
        var tc = 0, td = 0;

        if (estado.notas.length === 0) {
            $b.append('<tr><td colspan="10" class="text-center text-muted py-4">' +
                      'No hay notas con ese filtro.</td></tr>');
            $('#np_pie').text('0 notas.');
            $('#kp_notas').text(0); $('#kp_credito').text(0); $('#kp_debito').text(0);
            return;
        }

        estado.notas.forEach(function (n) {
            var credito = n.clase === 'CREDITO';
            if (credito) { tc += num(n.total); } else { td += num(n.total); }

            $b.append(
                '<tr>' +
                '<td><b>' + esc(n.numero_nota) + '</b>' +
                  (n.timbrado ? '<br><small class="text-muted">timb. ' + esc(n.timbrado) + '</small>' : '') + '</td>' +
                '<td><span class="' + (credito ? 'txt-credito' : 'txt-debito') + '">' +
                  (credito ? 'CRÉDITO' : 'DÉBITO') + '</span></td>' +
                '<td>' + esc(NOMBRE_MOTIVO[n.motivo] || n.motivo) + '</td>' +
                '<td>' + fecha_corta(n.fecha) + '</td>' +
                '<td>' + esc(n.nomprov || '—') +
                  (n.ruc ? '<br><small class="text-muted">' + esc(n.ruc) + '</small>' : '') + '</td>' +
                '<td>' + (n.numero_factura ? esc(n.numero_factura)
                      : '<span class="text-muted">sin factura</span>') + '</td>' +
                '<td class="text-end"><b>' + fmt(n.total) + '</b>' +
                  (n.moneda ? ' <small class="text-muted">' + esc(n.moneda) + '</small>' : '') + '</td>' +
                '<td class="text-end">' + (n.saldo_factura === null || n.saldo_factura === undefined
                      ? '<span class="text-muted">—</span>'
                      : '<span class="' + (num(n.saldo_factura) <= 0 ? 'txt-ok' : '') + '">' +
                        fmt(n.saldo_factura) + '</span>') + '</td>' +
                '<td><small>' + esc(n.toca_stock) + '</small></td>' +
                '<td class="text-end">' +
                  '<button type="button" class="btn btn-sm btn-soft-danger np-anular" ' +
                          'data-codigo="' + esc(n.codigo_nota_prov) + '" ' +
                          'data-numero="' + esc(n.numero_nota) + '" title="Anular">' +
                    '<i class="ri-close-circle-line"></i></button>' +
                '</td></tr>'
            );
        });

        $('#np_pie').text(estado.notas.length + (estado.notas.length === 1 ? ' nota.' : ' notas.'));
        $('#kp_notas').text(estado.notas.length);
        $('#kp_credito').text(fmt(tc));
        $('#kp_debito').text(fmt(td));
    }

    /* ---------------------------------------------------------------------
       EL MODAL
       --------------------------------------------------------------------- */

    function nueva() {
        estado.proveedor = null;
        estado.factura = null;
        estado.productos = [];
        estado.lotes = [];
        estado.conceptos = [];

        $('#np_titulo').text('Cargar nota del proveedor');
        $('#np_f_clase').val('CREDITO');
        $('#np_codprov').val('');
        $('#np_codigo_moneda').val('');
        $('#np_prov_buscar').val('');
        $('#np_prov_resultados').empty();
        $('#np_numero').val('');
        $('#np_timbrado').val('');
        $('#np_f_fecha').val(hoy_iso());
        $('#np_factura').html('<option value="">Ninguna (crédito suelto)</option>');
        $('#np_almacen').val('');
        $('#np_observacion').val('');
        $('#np_ficha').hide().empty();
        aviso('');

        motivos_de_clase();
        ajustar_por_motivo();
        totales();

        $('#modalnp').modal('show');
    }

    function motivos_de_clase() {
        var clase = $('#np_f_clase').val();
        var $s = $('#np_f_motivo').empty();
        (MOTIVOS[clase] || []).forEach(function (m) {
            $s.append('<option value="' + m[0] + '">' + m[1] + '</option>');
        });
    }

    function ajustar_por_motivo() {
        var esDev = $('#np_f_motivo').val() === 'DEVOLUCION';

        $('#np_bloque_devolucion').toggle(esDev);
        $('#np_bloque_conceptos').toggle(!esDev);

        if (!esDev && estado.conceptos.length === 0) { agregar_concepto(); }
        if (esDev) { pintar_productos(); } else { pintar_conceptos(); }
        totales();
    }

    /* ---------------------------------------------------------------------
       PROVEEDOR Y FACTURA
       --------------------------------------------------------------------- */

    var timerProv = null;

    function buscar_proveedores() {
        var q = $('#np_prov_buscar').val();
        if (!q || q.length < 2) { $('#np_prov_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_proveedores', { q: q }).done(function (r) {
            var $c = $('#np_prov_resultados').empty();
            if (!r || !r.success || !r.proveedores || r.proveedores.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.proveedores.forEach(function (p) {
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(p.nomprov) + '</b>' +
                          (p.ruc ? ' <span class="text-muted">' + esc(p.ruc) + '</span>' : '') +
                          (num(p.deuda) > 0 ? '<br><small>deuda ' + fmt(p.deuda) + '</small>' : ''))
                    .on('click', function () { elegir_proveedor(p); })
                    .appendTo($c);
            });
        });
    }

    function elegir_proveedor(p) {
        estado.proveedor = p;
        $('#np_codprov').val(p.codprov);
        $('#np_prov_buscar').val(p.nomprov);
        $('#np_prov_resultados').empty();
        cargar_facturas(p.codprov);
    }

    function cargar_facturas(codprov) {
        $.getJSON(API + '?op=facturas', { codprov: codprov }).done(function (r) {
            var $s = $('#np_factura').html('<option value="">Ninguna (crédito suelto)</option>');
            if (!r || !r.success) { return; }

            (r.facturas || []).forEach(function (f) {
                $s.append('<option value="' + esc(f.codigo_factura) + '" ' +
                          'data-moneda="' + esc(f.codigo_tipo_de_monedas) + '" ' +
                          'data-saldo="' + esc(f.saldo) + '" ' +
                          'data-recepciones="' + esc(f.recepciones) + '">' +
                          esc(f.numero_factura) + ' — ' + fecha_corta(f.fecha) +
                          ' — total ' + fmt(f.total) + ' — saldo ' + fmt(f.saldo) + '</option>');
            });

            if ((r.facturas || []).length === 0) {
                aviso('Ese proveedor no tiene facturas cargadas. La nota se puede cargar igual, pero queda como crédito suelto.', 'info');
            }
        });
    }

    function elegir_factura() {
        var $o = $('#np_factura').find('option:selected');
        var cf = $('#np_factura').val();

        estado.factura = cf ? {
            codigo_factura: cf,
            codigo_moneda: $o.data('moneda'),
            saldo: num($o.data('saldo')),
            recepciones: parseInt($o.data('recepciones'), 10) || 0
        } : null;

        $('#np_codigo_moneda').val(estado.factura ? estado.factura.codigo_moneda : '');

        pintar_ficha();

        if (!cf) {
            estado.productos = []; estado.lotes = [];
            pintar_productos();
            return;
        }

        /* Si la factura no tiene recepciones enganchadas no se sabe cuanto se
           recibio: se puede devolver igual, pero sin tope. */
        if (estado.factura.recepciones === 0) {
            aviso('Esa factura no tiene recepciones enganchadas: no hay contra qué comparar las cantidades, así que no se controla cuánto se puede devolver.', 'warning');
        } else {
            aviso('');
        }

        cargar_productos();
    }

    function cargar_productos() {
        if (!estado.factura) { return; }

        $.getJSON(API + '?op=productos', {
            codigo_factura: estado.factura.codigo_factura,
            codigo_almacen: $('#np_almacen').val()
        }).done(function (r) {
            if (!r || !r.success) { return; }
            estado.productos = (r.productos || []).map(function (p) {
                return $.extend({}, p, { elegido: false, devuelve: '', lote: '' });
            });
            estado.lotes = r.lotes || [];
            pintar_productos();
            totales();
        });
    }

    function pintar_ficha() {
        var p = estado.proveedor, f = estado.factura;
        if (!p) { $('#np_ficha').hide(); return; }

        var html =
            '<div class="dato"><small>Proveedor</small><b>' + esc(p.nomprov) + '</b></div>' +
            '<div class="dato"><small>RUC</small>' + esc(p.ruc || '—') + '</div>';

        if (f) {
            html += '<div class="dato"><small>Saldo de la factura</small><b>' + fmt(f.saldo) + '</b></div>' +
                    '<div class="dato"><small>Recepciones enganchadas</small>' +
                    (f.recepciones > 0 ? f.recepciones : 'ninguna') + '</div>';
        }

        $('#np_ficha').html(html).show();
    }

    /* ---------------------------------------------------------------------
       LA DEVOLUCION
       --------------------------------------------------------------------- */

    function lotes_de(codigo_producto) {
        return estado.lotes.filter(function (l) {
            return String(l.codigo_producto) === String(codigo_producto);
        });
    }

    function pintar_productos() {
        var $b = $('#tabla_np_dev tbody').empty();

        if (!estado.factura) {
            $b.append('<tr><td colspan="9" class="text-center text-muted py-3">' +
                      'Elegí la factura para ver lo que se recibió.</td></tr>');
            $('#np_pie_dev').text('');
            return;
        }

        if (estado.productos.length === 0) {
            $b.append('<tr><td colspan="9" class="text-center text-muted py-3">' +
                      'Esa factura no tiene recepciones con productos.</td></tr>');
            $('#np_pie_dev').text('Sin productos para devolver.');
            return;
        }

        estado.productos.forEach(function (p, i) {
            var dev = p.devoluble === null || p.devoluble === undefined ? null : num(p.devoluble);
            var sinSaldo = dev !== null && dev <= 0;

            var lotes = lotes_de(p.codigo_producto);
            var opLotes = '<option value="">FEFO (el que vence antes)</option>';
            lotes.forEach(function (l) {
                opLotes += '<option value="' + esc(l.Codigo_lote) + '">' +
                           esc(l.numero_lote || ('lote ' + l.Codigo_lote)) +
                           (l.Fecha_vencimiento ? ' — vence ' + fecha_corta(l.Fecha_vencimiento) : '') +
                           ' — hay ' + cant(l.hay) + '</option>';
            });

            $b.append(
                '<tr data-i="' + i + '" class="' + (sinSaldo ? 'text-muted' : '') + '">' +
                '<td><input type="checkbox" class="form-check-input p-check"' +
                  (sinSaldo ? ' disabled' : '') + '></td>' +
                '<td>' + esc(p.producto) +
                  (p.nombre_unidad ? ' <small class="text-muted">' + esc(p.nombre_unidad) + '</small>' : '') +
                  (parseInt(p.gestiona_stock, 10) === 1 ? '' :
                    '<br><small class="text-muted">no lleva stock</small>') + '</td>' +
                '<td class="text-end">' + cant(p.recibido) + '</td>' +
                '<td class="text-end">' + (dev === null
                      ? '<span class="text-muted">sin tope</span>'
                      : (sinSaldo ? '<span class="txt-credito">ya devuelto</span>' : cant(dev))) + '</td>' +
                '<td class="text-end">' + cant(p.hay) + '</td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm num p-dev"' +
                  (sinSaldo ? ' disabled' : '') + '></td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm num p-precio" ' +
                  'value="' + esc(p.precio_unitario) + '"></td>' +
                '<td>' + (lotes.length > 0
                      ? '<select class="form-select form-select-sm p-lote">' + opLotes + '</select>'
                      : '<span class="text-muted small">sin lotes</span>') + '</td>' +
                '<td class="text-end p-importe">0</td>' +
                '</tr>'
            );
        });

        $('#np_pie_dev').text(estado.productos.length +
            (estado.productos.length === 1 ? ' producto recibido.' : ' productos recibidos.'));
        recalcular_productos();
    }

    function recalcular_productos() {
        $('#tabla_np_dev tbody tr').each(function () {
            var $t = $(this);
            var i = parseInt($t.data('i'), 10);
            if (isNaN(i) || !estado.productos[i]) { return; }

            var p = estado.productos[i];
            var q = num($t.find('.p-dev').val());
            var tope = p.devoluble === null || p.devoluble === undefined ? null : num(p.devoluble);

            if (tope !== null && q > tope) { $t.find('.p-dev').addClass('is-invalid'); }
            else { $t.find('.p-dev').removeClass('is-invalid'); }

            $t.find('.p-importe').text(fmt(q * num($t.find('.p-precio').val())));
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
        var $b = $('#tabla_np_con tbody').empty();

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

        $('#np_pie_con').text(estado.conceptos.length === 0
            ? 'Todavía no cargaste nada.'
            : estado.conceptos.length + (estado.conceptos.length === 1 ? ' concepto.' : ' conceptos.'));
    }

    function leer_conceptos() {
        var salida = [];
        $('#tabla_np_con tbody tr').each(function () {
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
       TOTALES  -  vista previa
       --------------------------------------------------------------------- */

    function totales() {
        var esDev = $('#np_f_motivo').val() === 'DEVOLUCION';
        var total = 0, iva = 0, exento = 0;

        if (esDev) {
            $('#tabla_np_dev tbody tr').each(function () {
                var $t = $(this);
                if (!$t.find('.p-check').is(':checked')) { return; }
                var i = parseInt($t.data('i'), 10);
                if (isNaN(i) || !estado.productos[i]) { return; }

                var q = num($t.find('.p-dev').val());
                if (q <= 0) { return; }

                var imp = Math.round(q * num($t.find('.p-precio').val()) * 100) / 100;
                var pct = num(estado.productos[i].porcentaje_impuesto);

                total += imp;
                if (pct > 0) { iva += Math.round(imp * pct / (100 + pct) * 100) / 100; }
                else { exento += imp; }
            });
        } else {
            $('#tabla_np_con tbody tr').each(function () {
                var $t = $(this);
                var imp = num($t.find('.c-imp').val());
                if (imp <= 0) { return; }
                var pct = num($t.find('.c-iva').val());

                total += imp;
                if (pct > 0) { iva += Math.round(imp * pct / (100 + pct) * 100) / 100; }
                else { exento += imp; }
            });
        }

        $('#np_t_exento').text(fmt(exento));
        $('#np_t_iva').text(fmt(iva));
        $('#np_t_total').text(fmt(total));

        /* Una nota de credito por mas que el saldo dejaria la factura en
           negativo. Avisarlo mientras se carga es mas util que el error
           despues de apretar Guardar. */
        if ($('#np_f_clase').val() === 'CREDITO' && estado.factura
            && total > estado.factura.saldo) {
            aviso('El saldo de esa factura es ' + fmt(estado.factura.saldo) +
                  ' y la nota va ' + fmt(total) + ': la base lo va a rechazar.', 'warning');
        }
    }

    /* ---------------------------------------------------------------------
       GUARDAR
       --------------------------------------------------------------------- */

    function guardar() {
        var clase  = $('#np_f_clase').val();
        var motivo = $('#np_f_motivo').val();
        var esDev  = motivo === 'DEVOLUCION';

        if (!$('#np_codprov').val()) { aviso('Elegí el proveedor.', 'danger'); return; }
        if ($.trim($('#np_numero').val() || '') === '') {
            aviso('Falta el número de la nota que mandó el proveedor.', 'danger');
            return;
        }

        var lineas = [];

        if (esDev) {
            if (!$('#np_almacen').val()) {
                aviso('Elegí el depósito del que sale la mercadería.', 'danger');
                return;
            }

            var excede = false;

            $('#tabla_np_dev tbody tr').each(function () {
                var $t = $(this);
                if (!$t.find('.p-check').is(':checked')) { return; }
                var i = parseInt($t.data('i'), 10);
                if (isNaN(i) || !estado.productos[i]) { return; }

                var p = estado.productos[i];
                var q = num($t.find('.p-dev').val());
                if (q <= 0) { return; }

                var tope = p.devoluble === null || p.devoluble === undefined ? null : num(p.devoluble);
                if (tope !== null && q > tope) { excede = true; return; }

                lineas.push({
                    codigo_producto: p.codigo_producto,
                    cantidad: q,
                    precio_unitario: num($t.find('.p-precio').val()),
                    porcentaje_impuesto: num(p.porcentaje_impuesto),
                    Codigo_lote: $t.find('.p-lote').val() || ''
                });
            });

            if (excede) {
                aviso('Hay líneas que devuelven más de lo recibido: mirá las marcadas en rojo.', 'danger');
                return;
            }
            if (lineas.length === 0) {
                aviso('Marcá al menos un producto y ponele cuánto se devuelve.', 'danger');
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

        var $btn = $('#np_btn_guardar').prop('disabled', true).text('Guardando…');

        $.post(API + '?op=guardar', {
            csrf: csrf(),
            clase: clase,
            motivo: motivo,
            codprov: $('#np_codprov').val(),
            numero_nota: $('#np_numero').val(),
            timbrado: $('#np_timbrado').val(),
            fecha: $('#np_f_fecha').val(),
            codigo_factura: $('#np_factura').val(),
            codigo_moneda: $('#np_codigo_moneda').val(),
            codigo_almacen: esDev ? $('#np_almacen').val() : '',
            observacion: $('#np_observacion').val(),
            lineas: JSON.stringify(lineas)
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { aviso((r && r.error) || 'No se pudo cargar la nota.', 'danger'); return; }

            $('#modalnp').modal('hide');
            listar();

            var n = r.nota || {};
            if (window.Swal) {
                Swal.fire({
                    icon: 'success',
                    title: 'Nota ' + (n.numero_nota || '') + ' cargada',
                    html: n.saldo_factura === null || n.saldo_factura === undefined
                        ? 'Quedó como crédito suelto, sin factura.'
                        : 'El saldo de la factura quedó en <b>' + fmt(n.saldo_factura) + '</b>.'
                });
            }
        })
        .fail(function (x) {
            var m = 'No se pudo cargar la nota.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            aviso(m, 'danger');
        })
        .always(function () { $btn.prop('disabled', false).text('Guardar la nota'); });
    }

    function anular(codigo, numero) {
        function hacer(motivo) {
            $.post(API + '?op=anular', { csrf: csrf(), codigo_nota_prov: codigo, motivo: motivo },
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
                title: 'Anular la nota ' + numero + '?',
                text: 'Si había sacado mercadería del depósito, esa mercadería vuelve a entrar. Y el saldo de la factura vuelve a subir.',
                input: 'text',
                inputPlaceholder: 'Por qué se anula (opcional)',
                icon: 'warning',
                showCancelButton: true,
                confirmButtonText: 'Anular',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(res.value || ''); } });
        } else if (confirm('Anular la nota ' + numero + '?')) {
            hacer('');
        }
    }

    /* ---------------------------------------------------------------------
       ARRANQUE
       --------------------------------------------------------------------- */

    function init() {
        $('#np_ver').on('click', listar);
        $('#np_nueva').on('click', nueva);
        $('#np_clase, #np_motivo, #np_desde, #np_hasta').on('change', listar);
        $('#np_texto').on('keyup', function (e) { if (e.which === 13) { listar(); } });

        $('#tabla_np').on('click', '.np-anular', function () {
            anular($(this).data('codigo'), $(this).data('numero'));
        });

        $('#np_f_clase').on('change', function () { motivos_de_clase(); ajustar_por_motivo(); });
        $('#np_f_motivo').on('change', ajustar_por_motivo);

        $('#np_prov_buscar').on('keyup', function () {
            clearTimeout(timerProv);
            timerProv = setTimeout(buscar_proveedores, 250);
        });

        $('#np_factura').on('change', elegir_factura);
        /* Cambiar el deposito cambia el stock que se muestra por lote. */
        $('#np_almacen').on('change', cargar_productos);

        $('#tabla_np_dev').on('input', '.p-dev, .p-precio', function () {
            if ($(this).hasClass('p-dev') && $.trim($(this).val()) !== '') {
                $(this).closest('tr').find('.p-check').prop('checked', true);
            }
            recalcular_productos();
            totales();
        });
        $('#tabla_np_dev').on('change', '.p-check, .p-lote', totales);

        $('#np_btn_concepto').on('click', function () { leer_conceptos(); agregar_concepto(); });
        $('#tabla_np_con').on('click', '.c-quitar', function () {
            var i = parseInt($(this).closest('tr').data('i'), 10);
            leer_conceptos();
            estado.conceptos.splice(i, 1);
            pintar_conceptos();
            totales();
        });
        $('#tabla_np_con').on('input change', '.c-imp, .c-iva', totales);

        $('#np_btn_guardar').on('click', guardar);

        listar();
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { NOTAP.init(); });
