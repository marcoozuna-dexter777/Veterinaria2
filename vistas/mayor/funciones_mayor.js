/* ===========================================================================
   MAYOR Y BALANCE DE SUMAS Y SALDOS

   Los dos salen de los mismos asientos: el Mayor es UNA cuenta en el
   tiempo, el Balance son TODAS a una fecha. Esta pantalla no calcula nada,
   solo muestra lo que devuelve el servidor. Cualquier suma hecha aca seria
   un segundo lugar donde el numero puede diferir del de la base.

   LA UNICA EXCEPCION es la comprobacion de que cuadra, que se vuelve a
   hacer en el navegador sobre los totales recibidos. Es a proposito: si el
   servidor dijera "cuadra" y los numeros de la pantalla no cuadraran, hay
   que enterarse. Se suma en enteros de diezmilesimas y no en decimales de
   JavaScript, porque 0.1 + 0.2 da 0.30000000000000004.
   =========================================================================== */
(function ($) {
    "use strict";

    var URL     = "../../controladores/mayor.php";
    var BALANCE = [];
    var ESCALA  = 10000;

    function aEntero(v) {
        var n = parseFloat(String(v === null || v === undefined ? 0 : v).replace(',', '.'));
        return isFinite(n) ? Math.round(n * ESCALA) : 0;
    }
    function fmt(v) {
        var e = aEntero(v);
        if (e === 0) { return ''; }
        var dec = (e % ESCALA === 0) ? 0 : 2;
        return (e / ESCALA).toLocaleString('es-PY',
            { minimumFractionDigits: dec, maximumFractionDigits: dec });
    }
    function fmt0(v) {
        var e = aEntero(v);
        var dec = (e % ESCALA === 0) ? 0 : 2;
        return (e / ESCALA).toLocaleString('es-PY',
            { minimumFractionDigits: dec, maximumFractionDigits: dec });
    }
    function esc(s) { return $('<div>').text(s === null || s === undefined ? '' : s).html(); }

    function aviso(t, c) {
        $('#mb_aviso').removeClass('d-none alert-danger alert-success alert-warning')
                      .addClass('alert-' + (c || 'danger')).text(t);
    }
    function limpiar() { $('#mb_aviso').addClass('d-none').text(''); }

    function errorDe(xhr, def) {
        var r = xhr.responseText;
        if (typeof r === 'string') { try { r = JSON.parse(r); } catch (e) { r = null; } }
        if (r && r.error) { return r.error; }
        if (xhr.status === 401) { return "Tu sesión venció. Volvé a entrar."; }
        return def;
    }

    /* Nunca new Date() sobre un texto de fecha: lo lee como UTC y en
       Paraguay (UTC-3) el día se corre uno para atrás. */
    function fechaLinda(f) {
        if (!f) { return ''; }
        var p = String(f).substring(0, 10).split('-');
        return p.length === 3 ? p[2] + '/' + p[1] + '/' + p[0] : f;
    }

    function params() {
        return $.param({ desde: $('#mb_desde').val() || '', hasta: $('#mb_hasta').val() || '',
                         solo_imputables: $('#mb_solo_imp').is(':checked') ? '1' : '0',
                         ver_sin_movimiento: $('#mb_ver_vacias').is(':checked') ? '1' : '0' });
    }

    /* ---------------------------------------------------------------------
       EL VEREDICTO
       --------------------------------------------------------------------- */
    function pintarVeredicto(v, res) {
        $('#mb_debe').text(fmt0(v.suma_debe));
        $('#mb_haber').text(fmt0(v.suma_haber));

        var r = aEntero(res.resultado);
        $('#mb_resultado').text(fmt0(res.resultado))
            .removeClass('mb-ok mb-mal').addClass(r >= 0 ? 'mb-ok' : 'mb-mal');
        $('#mb_res_detalle').text('ingresos ' + fmt0(res.ingresos)
            + ' − costos ' + fmt0(res.costos) + ' − gastos ' + fmt0(res.gastos));

        /* Se vuelve a comprobar aca sobre los totales recibidos. */
        var dif = aEntero(v.suma_debe) - aEntero(v.suma_haber);
        var cuadra = (dif === 0);

        $('#mb_cuadra').text(cuadra ? 'SÍ' : 'NO')
                       .removeClass('mb-ok mb-mal').addClass(cuadra ? 'mb-ok' : 'mb-mal');

        var el = $('#mb_veredicto').removeClass('d-none alert-success alert-danger alert-warning');
        if (cuadra && aEntero(v.suma_debe) === 0) {
            el.addClass('alert-warning').html(
                '<strong>No hay movimientos en este período.</strong> '
              + 'Probá sin fechas, o generá los asientos automáticos desde el Libro Diario.');
        } else if (cuadra) {
            el.addClass('alert-success').html(
                '<strong>El balance cuadra.</strong> '
              + (v.cuentas_con_movimiento || 0) + ' cuenta(s) con movimiento. '
              + 'Las dos sumas dan ' + fmt0(v.suma_debe) + '.');
        } else {
            el.addClass('alert-danger').html(
                '<strong>El balance NO cuadra.</strong> La diferencia es ' + fmt0(dif) + '. '
              + 'Hay un asiento mal: revisá el control del Libro Diario antes de usar esto.');
        }
    }

    /* ---------------------------------------------------------------------
       EL BALANCE
       --------------------------------------------------------------------- */
    function pintarBalance(filas) {
        BALANCE = filas;
        if (!filas.length) {
            $('#mb_bal_cuerpo').html('<tr><td colspan="6" class="text-muted">'
                + 'Ninguna cuenta se movió en este período.</td></tr>');
            $('#mb_bal_pie').empty();
            return;
        }

        var html = filas.map(function (c) {
            var agrupa = c.imputable !== 'SI';
            return '<tr class="n' + c.nivel + (agrupa ? ' agrupa' : '') + '">'
                 + '<td class="mb-cod">' + esc(c.codigo) + '</td>'
                 + '<td style="padding-left:' + (0.5 + (parseInt(c.nivel,10) - 1) * 1.1) + 'rem">'
                 +   esc(c.nombre)
                 +   (c.dada_de_baja === 'SI'
                        ? ' <span class="badge bg-secondary">de baja</span>' : '')
                 + '</td>'
                 + '<td class="mb-imp">' + fmt(c.debe) + '</td>'
                 + '<td class="mb-imp">' + fmt(c.haber) + '</td>'
                 + '<td class="mb-imp">' + fmt(c.saldo_deudor) + '</td>'
                 + '<td class="mb-imp">' + fmt(c.saldo_acreedor) + '</td>'
                 + '</tr>';
        });

        $('#mb_bal_cuerpo').html(html.join(''));
    }

    function pintarPie(v) {
        var difS = aEntero(v.saldo_deudor) - aEntero(v.saldo_acreedor);
        $('#mb_bal_pie').html(
            '<tr><th colspan="2" class="text-end">TOTALES (sólo imputables)</th>'
          + '<th class="mb-imp">' + fmt0(v.suma_debe) + '</th>'
          + '<th class="mb-imp">' + fmt0(v.suma_haber) + '</th>'
          + '<th class="mb-imp">' + fmt0(v.saldo_deudor) + '</th>'
          + '<th class="mb-imp">' + fmt0(v.saldo_acreedor) + '</th></tr>'
          + '<tr><td colspan="2" class="text-end small text-muted">Diferencia</td>'
          + '<td colspan="2" class="mb-imp ' + (aEntero(v.dif_sumas) === 0 ? 'mb-ok' : 'mb-mal') + '">'
          +   (aEntero(v.dif_sumas) === 0 ? 'cuadra' : fmt0(v.dif_sumas)) + '</td>'
          + '<td colspan="2" class="mb-imp ' + (difS === 0 ? 'mb-ok' : 'mb-mal') + '">'
          +   (difS === 0 ? 'cuadra' : fmt0(difS)) + '</td></tr>');
    }

    function cargarBalance() {
        limpiar();
        $.ajax({ url: URL + "?op=balance&" + params(), type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo.'); return; }
             pintarBalance(r.balance || []);
             pintarPie(r.veredicto || {});
             pintarVeredicto(r.veredicto || {}, r.resultado || {});
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo armar el balance.')); });
    }

    /* ---------------------------------------------------------------------
       EL MAYOR
       --------------------------------------------------------------------- */
    function cargarMayor() {
        var c = $('#mb_cuenta').val();
        if (!c) {
            $('#mb_may_cuerpo').html('<tr><td colspan="6" class="text-muted">Elegí una cuenta arriba.</td></tr>');
            $('#mb_may_pie').empty(); $('#mb_may_cab').empty();
            return;
        }

        $.ajax({ url: URL + "?op=mayor&codigo_cuenta=" + encodeURIComponent(c) + "&" + params(),
                 type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo.'); return; }
             limpiar();

             var cu = r.cuenta, t = r.totales;

             $('#mb_may_cab').html(
                 '<strong>' + esc(cu.codigo) + ' ' + esc(cu.nombre) + '</strong> · '
               + 'cuenta ' + (cu.naturaleza === 'D' ? 'deudora' : 'acreedora')
               + ' · saldo anterior al período: <span class="mb-imp">'
               + fmt0(cu.saldo_anterior) + '</span>');

             var filas = (r.movimientos || []).map(function (m) {
                 return '<tr class="' + (m.anulado === 'SI' ? 'anul' : '') + '">'
                      + '<td class="mb-imp">' + esc(m.numero) + '</td>'
                      + '<td>' + fechaLinda(m.fecha) + '</td>'
                      + '<td>' + esc(m.concepto)
                      +   (m.concepto !== m.concepto_asiento
                            ? '<div class="small text-muted">' + esc(m.concepto_asiento) + '</div>' : '')
                      +   (m.anulado === 'SI' ? ' <span class="badge bg-secondary">anulado</span>' : '')
                      + '</td>'
                      + '<td class="mb-imp">' + fmt(m.debe) + '</td>'
                      + '<td class="mb-imp">' + fmt(m.haber) + '</td>'
                      + '<td class="mb-imp">' + fmt0(m.saldo) + '</td>'
                      + '</tr>';
             });

             $('#mb_may_cuerpo').html(filas.length ? filas.join('')
                 : '<tr><td colspan="6" class="text-muted">'
                 + 'Esta cuenta no tuvo movimientos en el período.</td></tr>');

             $('#mb_may_pie').html(
                 '<tr><th colspan="3" class="text-end">Totales del período ('
               +   (t.movimientos || 0) + ' movimiento(s))</th>'
               + '<th class="mb-imp">' + fmt0(t.total_debe) + '</th>'
               + '<th class="mb-imp">' + fmt0(t.total_haber) + '</th>'
               + '<th class="mb-imp">' + fmt0(t.saldo_final) + '</th></tr>');
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo leer el mayor.')); });
    }

    /* ---------------------------------------------------------------------
       CSV

       Con BOM y separador punto y coma: es lo que Excel en castellano abre
       sin preguntar nada. Sin el BOM los acentos salen rotos, y con coma
       mete todo en una sola columna porque la coma es el separador decimal.
       --------------------------------------------------------------------- */
    $(document).on('click', '#mb_csv', function () {
        if (!BALANCE.length) { aviso('No hay nada para bajar.', 'warning'); return; }

        var filas = [['Codigo','Cuenta','Nivel','Imputable','Debe','Haber','Saldo deudor','Saldo acreedor']];
        BALANCE.forEach(function (c) {
            filas.push([c.codigo, c.nombre, c.nivel, c.imputable,
                        c.debe, c.haber, c.saldo_deudor, c.saldo_acreedor]);
        });

        var txt = '﻿' + filas.map(function (f) {
            return f.map(function (v) {
                var s = String(v === null || v === undefined ? '' : v);
                return (s.indexOf(';') !== -1 || s.indexOf('"') !== -1)
                     ? '"' + s.replace(/"/g, '""') + '"' : s;
            }).join(';');
        }).join('\r\n');

        var a = document.createElement('a');
        a.href = URL_crear(txt);
        a.download = 'balance_sumas_y_saldos.csv';
        document.body.appendChild(a); a.click(); document.body.removeChild(a);
        setTimeout(function () { window.URL.revokeObjectURL(a.href); }, 1000);
    });

    function URL_crear(texto) {
        return window.URL.createObjectURL(new Blob([texto], { type: 'text/csv;charset=utf-8;' }));
    }

    /* --------------------------------------------------------------------- */
    $(document).on('change', '#mb_desde, #mb_hasta, #mb_solo_imp, #mb_ver_vacias', function () {
        cargarBalance();
        if ($('#mb_cuenta').val()) { cargarMayor(); }
    });
    $(document).on('change', '#mb_cuenta', cargarMayor);

    $(function () {
        $.ajax({ url: URL + "?op=inicio", type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo cargar.'); return; }

             $('#mb_cuenta').html('<option value="">— elegí una cuenta —</option>'
               + (r.cuentas || []).map(function (c) {
                     return '<option value="' + c.codigo_cuenta + '">'
                          + esc(c.codigo) + '  ' + esc(c.nombre) + '</option>';
                 }).join(''));

             pintarBalance(r.balance || []);
             pintarPie(r.veredicto || {});
             pintarVeredicto(r.veredicto || {}, r.resultado || {});
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo cargar la pantalla.')); });
    });

})(jQuery);
