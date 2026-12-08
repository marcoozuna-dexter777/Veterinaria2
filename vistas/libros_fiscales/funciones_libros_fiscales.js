/* =========================================================================
   LIBROS FISCALES: VENTAS, COMPRAS Y LIQUIDACION DE IVA

   Pantalla de solo lectura. Los TOTALES NO SE CALCULAN ACA: vienen del
   servidor, en el segundo conjunto de resultados de cada procedimiento.
   Sumar en JavaScript las filas que se ven daria el total de la pagina, y un
   libro cuyos totales dependen de lo que este scrolleado no sirve para
   declarar.

   Las tres pestanas se piden de una sola vez al apretar Ver: son del mismo
   periodo y se mira una al lado de la otra. Cargarlas de a una al cambiar de
   pestana haria que los tres numeros puedan ser de periodos distintos sin
   que se note.
   ========================================================================= */

var URL_LF = '../../controladores/libros_fiscales.php';

/* Lo ultimo que trajo el servidor. Se guarda para exportar: asi el CSV sale
   del libro COMPLETO y no de lo que esta dibujado. */
var LF_DATOS = { ventas: null, compras: null, liquidacion: null, desde: '', hasta: '' };


/* ---------------------------------------------------------------- formato */

/* Guaranies: sin decimales y con punto de miles. La moneda base del sistema
   es PYG con decimales = 0, asi que mostrar centimos seria inventar
   precision. Los importes en otra moneda no se muestran en estos totales
   -quedan informados aparte- justamente para no mezclar. */
function nLF(v) {
    var n = Number(v);
    if (v === null || v === undefined || v === '' || isNaN(n)) { return '—'; }
    return n.toLocaleString('es-PY', { maximumFractionDigits: 0 });
}

function fLF(v) {
    if (!v) { return ''; }
    /* Se corta la cadena, NO se usa new Date: con 'aaaa-mm-dd' el navegador
       interpreta UTC y en Paraguay -UTC-03- la fecha se corre un dia para
       atras. Es el mismo problema de claude/fechas-datetime-sqlserver.md. */
    var s = String(v).substring(0, 10).split('-');
    return s.length === 3 ? (s[2] + '/' + s[1] + '/' + s[0]) : String(v);
}

function esc(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}

function avisoLF(clase, html) {
    $('#lf_aviso').removeClass('d-none alert-danger alert-warning alert-info alert-success')
                  .addClass('alert-' + clase).html(html);
}

function ocultarAvisoLF() {
    $('#lf_aviso').addClass('d-none');
}


/* ---------------------------------------------------------------- periodo */

function hoyLocal() {
    /* La fecha de HOY en la zona del navegador, armada a mano. toISOString()
       convierte a UTC: a las 21:30 en Paraguay devolveria el dia siguiente, y
       el "mes actual" saltaria de mes la ultima noche. */
    var d = new Date();
    var mm = String(d.getMonth() + 1).padStart(2, '0');
    var dd = String(d.getDate()).padStart(2, '0');
    return d.getFullYear() + '-' + mm + '-' + dd;
}

function ponerMes(desplazamiento) {
    var hoy = hoyLocal().split('-');
    var anio = Number(hoy[0]), mes = Number(hoy[1]) + desplazamiento;

    while (mes < 1)  { mes += 12; anio -= 1; }
    while (mes > 12) { mes -= 12; anio += 1; }

    var mm = String(mes).padStart(2, '0');
    /* El dia 0 del mes siguiente es el ultimo del mes pedido: asi no hay que
       saber cuales tienen 30, 31 o 28, ni acordarse de los bisiestos. */
    var ultimo = new Date(anio, mes, 0).getDate();

    $('#lf_desde').val(anio + '-' + mm + '-01');
    $('#lf_hasta').val(anio + '-' + mm + '-' + String(ultimo).padStart(2, '0'));
}


/* ------------------------------------------------------------ el pedido */

$(document).on('click', '#lf_btn_ver', function () { cargarTodo(); });

$(document).on('click', '#lf_btn_mes_actual', function () {
    ponerMes(0); cargarTodo();
});

$(document).on('click', '#lf_btn_mes_anterior', function () {
    ponerMes(-1); cargarTodo();
});

function cargarTodo() {
    var desde = $('#lf_desde').val(), hasta = $('#lf_hasta').val();

    if (!desde || !hasta) {
        avisoLF('warning', 'Elegí el período: desde y hasta.');
        return;
    }
    if (hasta < desde) {
        avisoLF('warning', 'El «hasta» es anterior al «desde».');
        return;
    }

    ocultarAvisoLF();
    var $b = $('#lf_btn_ver').prop('disabled', true).text('Buscando…');

    LF_DATOS.desde = desde;
    LF_DATOS.hasta = hasta;

    var p = { desde: desde, hasta: hasta };

    /* Los tres a la vez. $.when espera a los tres y recien entonces dibuja:
       si se dibujara cada uno al llegar, durante un segundo la pantalla
       mostraria ventas del periodo nuevo y compras del anterior. */
    $.when(
        $.ajax({ url: URL_LF + '?op=ventas',      type: 'GET', dataType: 'json', data: p }),
        $.ajax({ url: URL_LF + '?op=compras',     type: 'GET', dataType: 'json', data: p }),
        $.ajax({ url: URL_LF + '?op=liquidacion', type: 'GET', dataType: 'json', data: p })
    )
    .done(function (rv, rc, rl) {
        var ventas = rv[0], compras = rc[0], liq = rl[0];

        if (!ventas || !ventas.success || !compras || !compras.success || !liq || !liq.success) {
            var e = (ventas && ventas.error) || (compras && compras.error) || (liq && liq.error)
                 || 'No se pudieron armar los libros.';
            avisoLF('danger', esc(e));
            return;
        }

        LF_DATOS.ventas      = ventas;
        LF_DATOS.compras     = compras;
        LF_DATOS.liquidacion = liq.liquidacion;

        dibujarVentas(ventas);
        dibujarCompras(compras);
        dibujarLiquidacion(liq.liquidacion);
    })
    .fail(function (xhr) {
        /* El 401 lo toma el manejador global de html/sesion_vencida.js. */
        if (xhr && xhr.status === 401) { return; }
        var m = 'No se pudieron armar los libros.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        avisoLF('danger', esc(m));
    })
    .always(function () { $b.prop('disabled', false).text('Ver'); });
}


/* -------------------------------------------------------- libro de ventas */

var COLS_VENTAS = [
    { k: 'fecha',          t: 'Fecha',        f: fLF },
    { k: 'tipo_documento', t: 'Tipo' },
    { k: 'numero',         t: 'Número',       clase: 'numero-doc' },
    { k: 'cliente',        t: 'Cliente' },
    { k: 'documento',      t: 'RUC / CI' },
    { k: 'gravado_10',     t: 'Gravado 10%',  num: true },
    { k: 'iva_10',         t: 'IVA 10%',      num: true },
    { k: 'gravado_5',      t: 'Gravado 5%',   num: true },
    { k: 'iva_5',          t: 'IVA 5%',       num: true },
    { k: 'exento',         t: 'Exento',       num: true },
    { k: 'total',          t: 'Total',        num: true }
];

function dibujarVentas(r) {
    var t = r.totales || {};

    $('#lf_tabla_ventas thead').html('<tr>' + COLS_VENTAS.map(function (c) {
        return '<th' + (c.num ? ' class="num"' : '') + '>' + esc(c.t) + '</th>';
    }).join('') + '<th></th></tr>');

    var $tb = $('#lf_tabla_ventas tbody').empty();

    if (!r.detalle.length) {
        $tb.append('<tr><td colspan="' + (COLS_VENTAS.length + 1) +
                   '" class="text-center text-muted py-3">No hay comprobantes en este período.</td></tr>');
    }

    r.detalle.forEach(function (f) {
        var anulada = String(f.anulada) === '1';
        var tds = COLS_VENTAS.map(function (c) {
            var v = f[c.k];
            var txt = c.num ? nLF(v) : (c.f ? c.f(v) : esc(v === null ? '' : v));
            var cl = (c.num ? 'num' : '');
            var cont = c.clase ? '<span class="' + c.clase + '">' + txt + '</span>' : txt;
            return '<td' + (cl ? ' class="' + cl + '"' : '') + '>' + cont + '</td>';
        }).join('');

        /* La nota de credito se marca con el signo, no con un color: el libro
           se imprime y se fotocopia, y en blanco y negro un color no dice
           nada. */
        var marca = anulada ? '<span class="badge bg-secondary">ANULADA</span>'
                  : (String(f.signo) === '-1' ? '<span class="badge bg-info">resta</span>' : '');

        $tb.append('<tr class="' + (anulada ? 'anulada' : '') + '">' + tds +
                   '<td>' + marca + '</td></tr>');
    });

    $('#lf_tabla_ventas tfoot').html(
        '<tr>' +
        '<td colspan="5">TOTALES del período</td>' +
        '<td class="num">' + nLF(t.gravado_10) + '</td>' +
        '<td class="num">' + nLF(t.iva_10) + '</td>' +
        '<td class="num">' + nLF(t.gravado_5) + '</td>' +
        '<td class="num">' + nLF(t.iva_5) + '</td>' +
        '<td class="num">' + nLF(t.exento) + '</td>' +
        '<td class="num">' + nLF(t.total) + '</td>' +
        '<td></td></tr>');

    var notas = [];
    notas.push('<b>' + nLF(t.documentos) + '</b> comprobantes');
    if (Number(t.anuladas) > 0) {
        notas.push('<b>' + nLF(t.anuladas) + '</b> anuladas, que aparecen y no suman');
    }
    notas.push('débito fiscal <b>' + nLF(t.debito_fiscal) + '</b>');
    if (Number(t.otras_tasas) !== 0) {
        notas.push('<span class="text-danger"><b>' + nLF(t.otras_tasas) +
                   '</b> en tasas que no son 0, 5 ni 10: hay que mirarlas antes de declarar</span>');
    }
    if (Number(t.sin_documento) > 0) {
        notas.push('<span class="text-warning-emphasis"><b>' + nLF(t.sin_documento) +
                   '</b> sin documento del cliente</span>');
    }

    $('#lf_ventas_resumen').html('<div class="nota-pie">' + notas.join(' · ') + '</div>');
}


/* ------------------------------------------------------- libro de compras */

var COLS_COMPRAS = [
    { k: 'fecha',         t: 'Fecha', f: fLF },
    { k: 'numero',        t: 'Número', clase: 'numero-doc' },
    { k: 'proveedor',     t: 'Proveedor' },
    { k: 'ruc',           t: 'RUC' },
    { k: 'gravado_10',    t: 'Gravado 10%', num: true },
    { k: 'iva_10',        t: 'IVA 10%',     num: true },
    { k: 'gravado_5',     t: 'Gravado 5%',  num: true },
    { k: 'iva_5',         t: 'IVA 5%',      num: true },
    { k: 'exento',        t: 'Exento',      num: true },
    { k: 'iva_declarado', t: 'IVA s/factura', num: true },
    { k: 'total',         t: 'Total',       num: true },
    { k: 'moneda',        t: 'Moneda' }
];

function dibujarCompras(r) {
    var t = r.totales || {};

    $('#lf_tabla_compras thead').html('<tr>' + COLS_COMPRAS.map(function (c) {
        return '<th' + (c.num ? ' class="num"' : '') + '>' + esc(c.t) + '</th>';
    }).join('') + '<th>No computa porque…</th></tr>');

    var $tb = $('#lf_tabla_compras tbody').empty();

    if (!r.detalle.length) {
        $tb.append('<tr><td colspan="' + (COLS_COMPRAS.length + 1) +
                   '" class="text-center text-muted py-3">No hay facturas en este período.</td></tr>');
    }

    r.detalle.forEach(function (f) {
        var anulada = String(f.anulada) === '1';
        var motivo  = f.motivo_no_computa;

        var tds = COLS_COMPRAS.map(function (c) {
            var v = f[c.k];
            var txt = c.num ? nLF(v) : (c.f ? c.f(v) : esc(v === null ? '' : v));
            var cl = (c.num ? 'num' : '');
            var cont = c.clase ? '<span class="' + c.clase + '">' + txt + '</span>' : txt;
            return '<td' + (cl ? ' class="' + cl + '"' : '') + '>' + cont + '</td>';
        }).join('');

        var clases = (anulada ? 'anulada ' : '') + (motivo && !anulada ? 'no-computa' : '');

        $tb.append('<tr class="' + clases + '">' + tds +
                   '<td>' + (motivo ? '<span class="text-dark">' + esc(motivo) + '</span>' : '') +
                   '</td></tr>');
    });

    $('#lf_tabla_compras tfoot').html(
        '<tr>' +
        '<td colspan="4">TOTALES que computan</td>' +
        '<td class="num">' + nLF(t.gravado_10) + '</td>' +
        '<td class="num">' + nLF(t.iva_10) + '</td>' +
        '<td class="num">' + nLF(t.gravado_5) + '</td>' +
        '<td class="num">' + nLF(t.iva_5) + '</td>' +
        '<td class="num">' + nLF(t.exento) + '</td>' +
        '<td class="num">—</td>' +
        '<td class="num">' + nLF(t.total) + '</td>' +
        '<td></td><td></td></tr>');

    var notas = [];
    notas.push('<b>' + nLF(t.documentos) + '</b> facturas');

    /* LAS ANULADAS SE DICEN TAMBIEN ACA.

       Antes solo las decia el libro de ventas. En compras, con las cinco
       facturas del periodo anuladas, el resumen quedaba en "5 facturas ·
       credito fiscal computable 0" y daba a entender que algo estaba mal
       cargado. El motivo es otro: no hay ninguna factura viva. */
    if (Number(t.anuladas) > 0) {
        notas.push('<b>' + nLF(t.anuladas) + '</b> anuladas, que aparecen y no suman');
    }

    notas.push('crédito fiscal computable <b>' + nLF(t.credito_fiscal) + '</b>');

    var pendientes = 0;

    if (Number(t.facturas_sin_desglosar) > 0) {
        pendientes += Number(t.facturas_sin_desglosar);
        notas.push('<span class="text-danger"><b>' + nLF(t.facturas_sin_desglosar) +
                   '</b> sin desglosar, con <b>' + nLF(t.credito_sin_desglosar) +
                   '</b> de IVA que todavía no se puede llevar separado por tasa</span>');
    }
    if (Number(t.en_otra_moneda) > 0) {
        pendientes += Number(t.en_otra_moneda);
        notas.push('<span class="text-danger"><b>' + nLF(t.en_otra_moneda) +
                   '</b> en otra moneda, sin convertir</span>');
    }
    if (Number(t.descuadradas) > 0) {
        notas.push('<span class="text-danger"><b>' + nLF(t.descuadradas) +
                   '</b> con el desglose descuadrado</span>');
    }
    if (Number(t.sin_ruc) > 0) {
        notas.push('<span class="text-warning-emphasis"><b>' + nLF(t.sin_ruc) +
                   '</b> con el proveedor sin RUC</span>');
    }

    $('#lf_compras_resumen').html('<div class="nota-pie">' + notas.join(' · ') + '</div>');

    /* El numerito en la pestana: lo que falta completar se ve sin tener que
       entrar a mirar. */
    var $b = $('#lf_badge_compras');
    if (pendientes > 0) { $b.removeClass('d-none').text(pendientes); }
    else { $b.addClass('d-none'); }
}


/* ----------------------------------------------------- liquidacion de IVA */

function dibujarLiquidacion(q) {
    if (!q) {
        $('#lf_liquidacion').html('<div class="text-muted">Sin datos para este período.</div>');
        return;
    }

    var resultado = Number(q.resultado_del_periodo);
    var aFavorFisco = resultado > 0;

    var h = '';

    h += '<div class="row g-3 mb-3">';
    h += '  <div class="col-md-4"><div class="kpi">' +
         '<small>Débito fiscal — el IVA de tus ventas</small><b>' + nLF(q.debito_fiscal) + '</b>' +
         '<div class="nota-pie">' + nLF(q.ventas_documentos) + ' comprobantes, ' +
         nLF(q.ventas_anuladas) + ' anuladas</div></div></div>';
    h += '  <div class="col-md-4"><div class="kpi">' +
         '<small>Crédito fiscal — el IVA de tus compras</small><b>' + nLF(q.credito_fiscal) + '</b>' +
         '<div class="nota-pie">' + nLF(q.compras_documentos) + ' facturas, ' +
         nLF(q.compras_anuladas) + ' anuladas</div></div></div>';
    h += '  <div class="col-md-4"><div class="kpi resultado">' +
         '<small>Resultado del período</small><b class="' +
         (aFavorFisco ? 'text-danger' : 'text-success') + '">' + nLF(Math.abs(resultado)) + '</b>' +
         '<div class="nota-pie">' +
         (resultado === 0 ? 'ni a pagar ni a favor'
                          : (aFavorFisco ? 'a pagar' : 'saldo a tu favor')) +
         '</div></div></div>';
    h += '</div>';

    /* El detalle por tasa, los dos lados uno al lado del otro. Es como se
       carga el Formulario 120 y como lo va a querer ver el contador. */
    h += '<div class="table-responsive"><table class="table table-sm">';
    h += '<thead class="table-light"><tr><th></th>' +
         '<th class="num">Gravado 10%</th><th class="num">IVA 10%</th>' +
         '<th class="num">Gravado 5%</th><th class="num">IVA 5%</th>' +
         '<th class="num">Exento</th><th class="num">IVA total</th></tr></thead><tbody>';

    h += '<tr><td><b>Ventas</b></td>' +
         '<td class="num">' + nLF(q.ventas_gravado_10) + '</td>' +
         '<td class="num">' + nLF(q.ventas_iva_10) + '</td>' +
         '<td class="num">' + nLF(q.ventas_gravado_5) + '</td>' +
         '<td class="num">' + nLF(q.ventas_iva_5) + '</td>' +
         '<td class="num">' + nLF(q.ventas_exento) + '</td>' +
         '<td class="num"><b>' + nLF(q.debito_fiscal) + '</b></td></tr>';

    h += '<tr><td><b>Compras</b></td>' +
         '<td class="num">' + nLF(q.compras_gravado_10) + '</td>' +
         '<td class="num">' + nLF(q.compras_iva_10) + '</td>' +
         '<td class="num">' + nLF(q.compras_gravado_5) + '</td>' +
         '<td class="num">' + nLF(q.compras_iva_5) + '</td>' +
         '<td class="num">' + nLF(q.compras_exento) + '</td>' +
         '<td class="num"><b>' + nLF(q.credito_fiscal) + '</b></td></tr>';

    h += '</tbody></table></div>';

    /* ===== LO QUE LE FALTA PARA SER CONFIABLE =====

       Esto no es un detalle de presentacion: es la diferencia entre un numero
       y un numero en el que se puede confiar. Si falta desglosar facturas, el
       credito fiscal de arriba esta INCOMPLETO, y decirlo es mas util que
       mostrar un total prolijo. */
    if (String(q.esta_completa) !== '1') {
        var faltan = [];

        if (Number(q.facturas_sin_desglosar) > 0) {
            faltan.push('<li><b>' + nLF(q.facturas_sin_desglosar) +
                ' factura(s) de proveedor sin desglosar por tasa</b>, con ' +
                nLF(q.credito_sin_desglosar) + ' de IVA. Ese IVA existe pero no se sabe ' +
                'cuánto es del 10% y cuánto del 5%, y no se reparte inventando. ' +
                'Si se completara, el resultado pasaría de ' + nLF(Math.abs(resultado)) +
                ' a <b>' + nLF(Math.abs(Number(q.resultado_si_se_desglosa_todo))) + '</b>. ' +
                'Se completa abriendo cada factura en Compras → Facturas de Proveedor.</li>');
        }

        if (Number(q.compras_en_otra_moneda) > 0) {
            faltan.push('<li><b>' + nLF(q.compras_en_otra_moneda) +
                ' factura(s) en otra moneda</b>, que no se convierten. Falta decidir qué ' +
                'cotización se usa y guardarla en la factura al grabarla: la de hace meses ' +
                'puede no estar cargada, y la de hoy no es la que correspondía.</li>');
        }

        $('#lf_liquidacion').html(h +
            '<div class="alert alert-warning mt-3">' +
            '<b>Esta liquidación está incompleta.</b><ul class="mb-0 mt-2">' +
            faltan.join('') + '</ul></div>' + piePrudencia());
    } else {
        /* OJO CON EL CARTEL VERDE.

           esta_completa = 1 significa "no queda nada sin desglosar ni en otra
           moneda". Eso es cierto tanto cuando las facturas estan todas bien
           cargadas como cuando NO HAY NINGUNA que computar -por ejemplo si
           las del periodo estan todas anuladas, que es lo que pasa hoy con
           las cinco de prueba-.

           Decir "todas las facturas estan desglosadas" en el segundo caso es
           una verdad que miente: da a entender que hay compras cargadas y
           correctas, y lo que hay es nada. Asi que se distinguen. */
        var computan = Number(q.compras_documentos) - Number(q.compras_anuladas);

        if (computan <= 0) {
            $('#lf_liquidacion').html(h +
                '<div class="alert alert-secondary mt-3 mb-0">' +
                (Number(q.compras_documentos) === 0
                    ? 'No hay facturas de compra en este período, así que no hay crédito fiscal.'
                    : 'Las ' + nLF(q.compras_documentos) + ' facturas de compra del período están ' +
                      '<b>anuladas</b>, así que no hay crédito fiscal. No es que falte cargar el ' +
                      'desglose: no hay ninguna factura vigente que desglosar.') +
                '</div>' + piePrudencia());
        } else {
            $('#lf_liquidacion').html(h +
                '<div class="alert alert-success mt-3 mb-0">' +
                'Las ' + nLF(computan) + ' facturas vigentes del período están desglosadas ' +
                'y en la moneda base.' +
                '</div>' + piePrudencia());
        }
    }
}

/* Va siempre, completa o no. No es un descargo de responsabilidad de adorno:
   son dos cosas concretas que el sistema NO sabe y el contador si. */
function piePrudencia() {
    return '<div class="nota-pie mt-3">' +
           'Esto es la <b>base</b> para armar la declaración, no la declaración. ' +
           'Quedan afuera, porque el sistema no los conoce: la proporcionalidad del ' +
           'crédito fiscal cuando hay ventas exentas, y los saldos a favor de períodos ' +
           'anteriores. Eso lo define tu contador.' +
           '</div>';
}


/* ------------------------------------------------------------ exportacion */

/* El CSV se arma de LF_DATOS, que es lo que trajo el servidor, y no de la
   tabla dibujada: asi baja el libro completo y los numeros salen crudos, sin
   el punto de miles, que es lo que Excel necesita para poder sumarlos.

   Separador punto y coma: con el Excel en español la coma es el separador
   decimal y un archivo con comas entra todo en una sola columna.

   BOM al principio: sin el, Excel abre el archivo como ANSI y los acentos
   salen roto. */
$(document).on('click', '#lf_btn_csv', function () {
    var activa = $('.nav-tabs .nav-link.active').attr('href');

    var cols, filas, nombre;

    if (activa === '#lf_tab_compras') {
        if (!LF_DATOS.compras) { avisoLF('warning', 'Primero apretá Ver.'); return; }
        cols = COLS_COMPRAS.concat([{ k: 'motivo_no_computa', t: 'No computa porque' },
                                    { k: 'anulada', t: 'Anulada' }]);
        filas = LF_DATOS.compras.detalle;
        nombre = 'libro_compras';
    } else if (activa === '#lf_tab_ventas') {
        if (!LF_DATOS.ventas) { avisoLF('warning', 'Primero apretá Ver.'); return; }
        cols = COLS_VENTAS.concat([{ k: 'signo', t: 'Signo' },
                                   { k: 'anulada', t: 'Anulada' }]);
        filas = LF_DATOS.ventas.detalle;
        nombre = 'libro_ventas';
    } else {
        avisoLF('info', 'La liquidación se mira en pantalla. El CSV es de los libros: ' +
                        'elegí la pestaña de ventas o de compras.');
        return;
    }

    var lineas = [cols.map(function (c) { return c.t; }).join(';')];

    filas.forEach(function (f) {
        lineas.push(cols.map(function (c) {
            var v = f[c.k];
            if (v === null || v === undefined) { return ''; }
            /* Las comillas dobles de adentro se duplican, que es como se
               escapan en CSV. */
            return '"' + String(v).replace(/"/g, '""') + '"';
        }).join(';'));
    });

    var csv = '﻿' + lineas.join('\r\n');
    var archivo = nombre + '_' + LF_DATOS.desde + '_a_' + LF_DATOS.hasta + '.csv';

    var a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8;' }));
    a.download = archivo;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    URL.revokeObjectURL(a.href);
});


/* ------------------------------------------------------------- el arranque */

$(document).ready(function () {
    /* Arranca en el mes en curso, que es el que se mira casi siempre. */
    ponerMes(0);
    cargarTodo();
});
