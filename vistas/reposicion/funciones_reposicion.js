/* =========================================================================
   REPOSICION: QUE HAY QUE COMPRAR

   Tres cosas que conviene tener presentes al leer esto:

   1. La cantidad a pedir se PROPONE y queda editable. Lo que se manda es lo
      que quedo en la caja, no lo que sugirio el sistema.

   2. Las cantidades escritas a mano se guardan en un mapa por codigo de
      producto ANTES de repintar la tabla. Si no, cada "Actualizar" borraria
      lo que la persona venia corrigiendo.

   3. El color acompana a la palabra, nunca la reemplaza: la columna
      SITUACION dice SIN STOCK, BAJO MINIMO, EN PUNTO DE PEDIDO, OK o SIN
      MINIMO DEFINIDO.
   ========================================================================= */
var REP = (function () {
    'use strict';

    var API = '../../controladores/reposicion.php';

    var estado = {
        productos: [],
        elegidos: {},    // codigo_producto -> true
        cantidades: {}   // codigo_producto -> cantidad escrita a mano
    };

    function esc(v) {
        if (v === null || v === undefined) { return ''; }
        return String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;')
                        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    function num(v) {
        var n = parseFloat(v);
        return isNaN(n) ? 0 : n;
    }

    /* Miles con punto, decimales con coma: como se escriben los numeros acá. */
    function fmt(v, dec) {
        var n = num(v);
        dec = dec === undefined ? 2 : dec;
        var s = n.toFixed(dec);
        var p = s.split('.');
        p[0] = p[0].replace(/\B(?=(\d{3})+(?!\d))/g, '.');
        return p.length > 1 ? p[0] + ',' + p[1] : p[0];
    }

    /* Sin decimales cuando son cero: "12" se lee mejor que "12,00". */
    function cant(v) {
        var n = num(v);
        return n === Math.floor(n) ? fmt(n, 0) : fmt(n, 2);
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#r_csrf').val(); }

    function hoy_mas(dias) {
        var d = new Date();
        d.setDate(d.getDate() + dias);
        return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) +
               '-' + ('0' + d.getDate()).slice(-2);
    }

    /* ---------------------------------------------------------------------
       EL LISTADO
       --------------------------------------------------------------------- */

    function listar() {
        guardar_cantidades_escritas();
        $('#r_pie').text('Calculando…');

        $.getJSON(API + '?op=listar', {
            codigo_almacen: $('#r_almacen').val(),
            dias:           $('#r_dias').val(),
            texto:          $('#r_texto').val(),
            todos:          $('#r_todos').is(':checked') ? '1' : '0'
        }).done(function (r) {
            if (!r || !r.success) { $('#r_pie').text('No se pudo armar el listado.'); return; }

            estado.productos = r.productos || [];
            pintar_resumen(r.resumen);
            pintar_listado();
        }).fail(function () {
            $('#r_pie').text('No se pudo armar el listado.');
        });
    }

    function pintar_resumen(x) {
        if (!x) { return; }
        $('#k_sin').text(x.sin_stock || 0);
        $('#k_bajo').text(x.bajo_minimo || 0);
        $('#k_reorden').text(x.en_punto_de_pedido || 0);
        $('#k_sinmin').text(x.sin_minimo_definido || 0);
    }

    function clases(sit) {
        if (sit === 'SIN STOCK')            { return { fila: 'fila-sinstock', txt: 'txt-sinstock' }; }
        if (sit === 'BAJO MINIMO')          { return { fila: 'fila-bajo',     txt: 'txt-sinstock' }; }
        if (sit === 'EN PUNTO DE PEDIDO')   { return { fila: '',              txt: 'txt-bajo' }; }
        if (sit === 'OK')                   { return { fila: '',              txt: 'txt-ok' }; }
        return { fila: '', txt: '' };
    }

    function pintar_listado() {
        var $b = $('#tabla_rep tbody').empty();

        if (estado.productos.length === 0) {
            $b.append('<tr><td colspan="11" class="text-center text-muted py-4">' +
                      (($('#r_todos').is(':checked'))
                        ? 'No hay productos que gestionen stock.'
                        : 'Nada para pedir: todo está por encima de su mínimo.') +
                      '</td></tr>');
            $('#r_pie').text('0 productos.');
            actualizar_barra();
            return;
        }

        estado.productos.forEach(function (p) {
            var c = clases(p.situacion);
            var cp = p.codigo_producto;

            /* La cantidad escrita a mano gana sobre la sugerida. */
            var valor = (estado.cantidades[cp] !== undefined && estado.cantidades[cp] !== '')
                ? estado.cantidades[cp] : (num(p.sugerido) > 0 ? cant(p.sugerido) : '');

            var marcado = estado.elegidos[cp] ? ' checked' : '';

            $b.append(
                '<tr class="' + c.fila + '" data-cp="' + esc(cp) + '">' +
                '<td><input type="checkbox" class="form-check-input r-check"' + marcado + '></td>' +
                '<td><b>' + esc(p.producto) + '</b>' +
                  (p.sku ? '<br><small class="text-muted">' + esc(p.sku) + '</small>' : '') + '</td>' +
                '<td class="text-end">' + cant(p.stock) +
                  (p.nombre_unidad ? ' <small class="text-muted">' + esc(p.nombre_unidad) + '</small>' : '') + '</td>' +
                '<td class="text-end">' + cant(p.stock_minimo) + '</td>' +
                '<td class="text-end">' + cant(p.punto_reorden) + '</td>' +
                '<td class="text-end">' + fmt(p.consumo_dia, 2) + '</td>' +
                '<td class="text-end">' + (p.dias_de_stock === null || p.dias_de_stock === undefined
                      ? '<span class="text-muted">—</span>' : esc(p.dias_de_stock)) + '</td>' +
                '<td class="text-end">' + (num(p.ya_pedido) > 0
                      ? cant(p.ya_pedido) +
                        '<br><small class="text-muted">' +
                          (num(p.en_orden) > 0 ? 'OC ' + cant(p.en_orden) : '') +
                          (num(p.en_orden) > 0 && num(p.en_solicitud) > 0 ? ' · ' : '') +
                          (num(p.en_solicitud) > 0 ? 'SC ' + cant(p.en_solicitud) : '') +
                        '</small>'
                      : '<span class="text-muted">—</span>') + '</td>' +
                '<td class="text-end"><input type="text" class="form-control form-control-sm cant r-cant" ' +
                      'value="' + esc(valor) + '"></td>' +
                '<td><span class="' + c.txt + '">' + esc(p.situacion) + '</span></td>' +
                '<td><small class="text-muted">' + esc(p.por_que) + '</small></td>' +
                '</tr>'
            );
        });

        $('#r_pie').text(estado.productos.length +
            (estado.productos.length === 1 ? ' producto en la lista.' : ' productos en la lista.'));
        actualizar_barra();
    }

    /* Ver la nota 2 del encabezado. */
    function guardar_cantidades_escritas() {
        $('#tabla_rep tbody tr').each(function () {
            var $t = $(this);
            var cp = $t.data('cp');
            if (cp === undefined) { return; }
            estado.cantidades[cp] = $.trim($t.find('.r-cant').val() || '');
            estado.elegidos[cp] = $t.find('.r-check').is(':checked') ? true : undefined;
            if (!estado.elegidos[cp]) { delete estado.elegidos[cp]; }
        });
    }

    /* ---------------------------------------------------------------------
       LA BARRA DE ABAJO
       --------------------------------------------------------------------- */

    function lineas_elegidas() {
        var salida = [];
        $('#tabla_rep tbody tr').each(function () {
            var $t = $(this);
            if (!$t.find('.r-check').is(':checked')) { return; }

            var cp = $t.data('cp');
            var c  = $.trim($t.find('.r-cant').val() || '').replace(/\./g, '').replace(',', '.');
            var n  = parseFloat(c);
            if (!cp || isNaN(n) || n <= 0) { return; }

            salida.push({ codigo_producto: cp, cantidad: n });
        });
        return salida;
    }

    function actualizar_barra() {
        var n = 0, total = 0;

        $('#tabla_rep tbody tr').each(function () {
            var $t = $(this);
            if (!$t.find('.r-check').is(':checked')) { return; }

            var cp = String($t.data('cp'));
            var c  = $.trim($t.find('.r-cant').val() || '').replace(/\./g, '').replace(',', '.');
            var q  = parseFloat(c);
            if (isNaN(q) || q <= 0) { return; }

            n++;

            var p = null;
            for (var i = 0; i < estado.productos.length; i++) {
                if (String(estado.productos[i].codigo_producto) === cp) { p = estado.productos[i]; break; }
            }
            if (p) { total += q * num(p.costo_promedio); }
        });

        $('#r_elegidos').text(n);
        $('#r_total').text(fmt(total, 0));
        $('#r_generar').prop('disabled', n === 0);
    }

    /* ---------------------------------------------------------------------
       GENERAR LA SOLICITUD
       --------------------------------------------------------------------- */

    function generar() {
        var lineas = lineas_elegidas();
        if (lineas.length === 0) {
            error('Marcá al menos un producto y ponele una cantidad.');
            return;
        }

        var alm = $('#r_alm_pedido').val();
        if (!alm) {
            error('Elegí el depósito del pedido.');
            return;
        }

        function hacer(motivo) {
            var $btn = $('#r_generar').prop('disabled', true).text('Generando…');

            $.post(API + '?op=generar_solicitud', {
                csrf: csrf(),
                codigo_almacen: alm,
                lineas: JSON.stringify(lineas),
                fecha_requerida: $('#r_requerida').val(),
                prioridad: $('#r_prioridad').val(),
                motivo: motivo
            }, null, 'json')
            .done(function (r) {
                if (!r || !r.success) { error((r && r.error) || 'No se pudo generar la solicitud.'); return; }

                var s = r.solicitud || {};
                if (window.Swal) {
                    Swal.fire({
                        icon: 'success',
                        title: 'Solicitud ' + (s.numero_sc || '') + ' generada',
                        html: 'Quedó en <b>BORRADOR</b> con ' + (s.lineas || lineas.length) +
                              ' línea(s). Enviala a aprobación desde <b>Solicitud de Compra</b>.'
                    });
                }

                /* Lo pedido ya no hay que volver a pedirlo: se limpia la
                   seleccion y se recalcula, para que aparezca en "ya
                   pedido" y no se duplique. */
                estado.elegidos = {};
                estado.cantidades = {};
                listar();
            })
            .fail(function (x) {
                var m = 'No se pudo generar la solicitud.';
                try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
                error(m);
            })
            .always(function () { $btn.prop('disabled', false).text('Generar solicitud de compra'); });
        }

        if (window.Swal) {
            Swal.fire({
                title: 'Pedir ' + lineas.length + ' producto(s)?',
                text: 'Se crea una Solicitud de Compra en BORRADOR. No compra nada todavía.',
                input: 'text',
                inputValue: 'Reposición por stock mínimo',
                inputPlaceholder: 'Motivo del pedido',
                icon: 'question',
                showCancelButton: true,
                confirmButtonText: 'Generar',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(res.value || ''); } });
        } else {
            hacer('Reposición por stock mínimo');
        }
    }

    /* ---------------------------------------------------------------------
       COPIAR LA LISTA
       --------------------------------------------------------------------- */

    function copiar() {
        var lineas = ['PRODUCTO\tSKU\tHAY\tMINIMO\tPTO PEDIDO\tSALE POR DIA\tDIAS DE STOCK\tYA PEDIDO\tPEDIR\tSITUACION'];

        estado.productos.forEach(function (p) {
            lineas.push([
                p.producto, p.sku || '', cant(p.stock), cant(p.stock_minimo),
                cant(p.punto_reorden), fmt(p.consumo_dia, 2),
                (p.dias_de_stock === null || p.dias_de_stock === undefined) ? '' : p.dias_de_stock,
                cant(p.ya_pedido), cant(p.sugerido), p.situacion
            ].join('\t'));
        });

        var texto = lineas.join('\n');

        /* El portapapeles moderno solo anda en https o en localhost. El
           textarea oculto es el camino que funciona en los dos casos. */
        var $t = $('<textarea>').css({ position: 'fixed', left: '-9999px' }).val(texto).appendTo('body');
        $t[0].select();
        var ok = false;
        try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
        $t.remove();

        if (window.Swal) {
            Swal.fire({
                icon: ok ? 'success' : 'info',
                title: ok ? 'Copiado' : 'No se pudo copiar solo',
                text: ok ? 'Pegalo en Excel con Ctrl+V.'
                         : 'Tu navegador no dejó copiar. Seleccioná la tabla a mano.'
            });
        }
    }

    /* ---------------------------------------------------------------------
       ARRANQUE
       --------------------------------------------------------------------- */

    function init() {
        $('#r_requerida').val(hoy_mas(7));

        $('#r_ver').on('click', listar);
        $('#r_almacen, #r_todos').on('change', listar);
        $('#r_dias').on('change', listar);
        $('#r_texto').on('keyup', function (e) { if (e.which === 13) { listar(); } });

        $('#r_todos_check').on('change', function () {
            var m = $(this).is(':checked');
            $('#tabla_rep tbody .r-check').prop('checked', m);
            actualizar_barra();
        });

        $('#tabla_rep').on('change', '.r-check', actualizar_barra);
        $('#tabla_rep').on('input', '.r-cant', actualizar_barra);

        /* Escribir una cantidad es decir "quiero este": marcarlo solo evita
           el clic de mas y el pedido que se olvida. */
        $('#tabla_rep').on('input', '.r-cant', function () {
            var $t = $(this).closest('tr');
            if ($.trim($(this).val()) !== '') { $t.find('.r-check').prop('checked', true); }
        });

        $('#r_generar').on('click', generar);
        $('#r_excel').on('click', copiar);

        listar();
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { REP.init(); });
