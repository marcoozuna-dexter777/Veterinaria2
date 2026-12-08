/* =========================================================================
   RECETAS Y CERTIFICADOS

   Dos cosas que conviene tener presentes al leer esto:

   1. Las fechas NUNCA se arman con new Date('2026-09-27'). Ese formato se
      interpreta como UTC, y en Paraguay devuelve el dia anterior. Las fechas
      se componen a partir de las partes.

   2. El color acompana a la palabra, nunca la reemplaza: la columna VIGENCIA
      dice VIGENTE, POR VENCER, VENCIDO o SIN VENCIMIENTO.
   ========================================================================= */
var DOC = (function () {
    'use strict';

    var API = '../../controladores/documentos.php';

    var estado = {
        documentos: [],
        veterinarios: [],
        mascota: null,        // la ficha de la mascota elegida
        vacunas: [],
        atenciones: [],
        clinica: null,
        lineas: []            // las lineas de la receta que se esta armando
    };

    var TIPOS = {
        RECETA:          'Receta',
        CERT_VACUNACION: 'Certificado de vacunación',
        CERT_SALUD:      'Certificado de salud',
        CONSTANCIA:      'Constancia'
    };

    var MESES = ['enero','febrero','marzo','abril','mayo','junio','julio',
                 'agosto','setiembre','octubre','noviembre','diciembre'];

    /* ---------------------------------------------------------------------
       HERRAMIENTAS
       --------------------------------------------------------------------- */

    function esc(v) {
        if (v === null || v === undefined) { return ''; }
        return String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;')
                        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    /* 'aaaa-mm-dd' o 'aaaa-mm-ddTHH:MM:SS' -> '27/09/2026'. Se parte el
       texto, no se construye un Date: ver la nota 1 del encabezado. */
    function fecha_corta(v) {
        if (!v) { return ''; }
        var p = String(v).substring(0, 10).split('-');
        if (p.length !== 3) { return String(v); }
        return p[2] + '/' + p[1] + '/' + p[0];
    }

    function fecha_larga(v) {
        if (!v) { return ''; }
        var p = String(v).substring(0, 10).split('-');
        if (p.length !== 3) { return String(v); }
        return parseInt(p[2], 10) + ' de ' + MESES[parseInt(p[1], 10) - 1] + ' de ' + p[0];
    }

    function hoy_iso() {
        var d = new Date();
        return d.getFullYear() + '-' +
               ('0' + (d.getMonth() + 1)).slice(-2) + '-' +
               ('0' + d.getDate()).slice(-2);
    }

    function edad_texto(meses) {
        if (meses === null || meses === undefined || meses === '') { return 'sin fecha de nacimiento'; }
        meses = parseInt(meses, 10);
        if (isNaN(meses)) { return 'sin fecha de nacimiento'; }
        if (meses < 12) { return meses + (meses === 1 ? ' mes' : ' meses'); }
        var a = Math.floor(meses / 12), m = meses % 12;
        return a + (a === 1 ? ' año' : ' años') + (m > 0 ? ' y ' + m + (m === 1 ? ' mes' : ' meses') : '');
    }

    function sexo_texto(s) {
        if (s === 'M') { return 'macho'; }
        if (s === 'H' || s === 'F') { return 'hembra'; }
        return '—';
    }

    function aviso(texto, clase) {
        var $a = $('#doc_aviso');
        if (!texto) { $a.hide(); return; }
        $a.removeClass('alert-danger alert-warning alert-info alert-success')
          .addClass('alert-' + (clase || 'info')).html(texto).show();
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#doc_form input[name=csrf]').val(); }

    /* ---------------------------------------------------------------------
       EL LISTADO
       --------------------------------------------------------------------- */

    function listar() {
        $('#d_pie').text('Cargando…');

        $.getJSON(API + '?op=listar', {
            tipo:   $('#d_tipo').val(),
            desde:  $('#d_desde').val(),
            hasta:  $('#d_hasta').val(),
            texto:  $('#d_texto').val(),
            estado: $('#d_estado').val()
        }).done(function (r) {
            if (!r || !r.success) { $('#d_pie').text('No se pudo leer el listado.'); return; }
            estado.documentos = r.documentos || [];
            pintar_listado();
        }).fail(function () {
            $('#d_pie').text('No se pudo leer el listado.');
        });
    }

    function clase_vigencia(v) {
        if (v === 'VENCIDO')    { return { fila: 'fila-vencido', txt: 'txt-vencido' }; }
        if (v === 'POR VENCER') { return { fila: 'fila-porvenc', txt: 'txt-porvenc' }; }
        return { fila: '', txt: '' };
    }

    function pintar_listado() {
        var $b = $('#tabla_doc tbody').empty();

        if (estado.documentos.length === 0) {
            $b.append('<tr><td colspan="9" class="text-center text-muted py-4">' +
                      'No hay documentos con ese filtro.</td></tr>');
            $('#d_pie').text('0 documentos.');
            return;
        }

        estado.documentos.forEach(function (d) {
            var c = clase_vigencia(d.vigencia);
            /* Un documento anulado se muestra TACHADO, con el motivo y quien
               lo anulo, en vez de desaparecer: el dueno puede volver con ese
               papel en la mano y hay que poder decirle por que no vale. La
               vigencia de un anulado no significa nada, asi que se reemplaza
               por la palabra ANULADO. */
            var anulado = parseInt(d.anulado, 10) === 1;

            var vig = anulado
                ? '<span class="txt-vencido">ANULADO</span>'
                : (d.vigencia === 'SIN VENCIMIENTO'
                    ? '<span class="text-muted">sin vencimiento</span>'
                    : '<span class="' + c.txt + '">' + esc(d.vigencia) + '</span>' +
                      (d.vigencia_hasta ? ' <span class="text-muted">(' + fecha_corta(d.vigencia_hasta) + ')</span>' : ''));

            $b.append(
                '<tr class="' + (anulado ? 'fila-anulada' : c.fila) + '">' +
                '<td><b>' + esc(d.numero_documento) + '</b>' +
                  (anulado ? '<span class="nota-baja">ANULADO el ' + fecha_corta(d.fecha_baja) +
                             (d.anulo ? ' por ' + esc(d.anulo) : '') +
                             (d.motivo_anulacion ? '<br>' + esc(d.motivo_anulacion) : '') +
                             '</span>' : '') + '</td>' +
                '<td>' + esc(TIPOS[d.tipo] || d.tipo) + '</td>' +
                '<td>' + fecha_corta(d.fecha) + '</td>' +
                '<td>' + esc(d.nommasc) + (d.nombre_especie ? ' <span class="text-muted">(' + esc(d.nombre_especie) + ')</span>' : '') + '</td>' +
                '<td>' + esc(d.nomclie) + '</td>' +
                '<td>' + esc(d.veterinario || '—') + '</td>' +
                '<td>' + esc(d.diagnostico || '—') + '</td>' +
                '<td>' + vig + '</td>' +
                '<td class="text-end">' +
                  /* Imprimir SI: es la unica forma de mostrarle al dueno el
                     papel con la franja de anulado. Anular no, ya lo esta. */
                  '<button type="button" class="btn btn-sm btn-soft-primary me-1 doc-imprimir" ' +
                          'data-numero="' + esc(d.numero_documento) + '" title="Imprimir">' +
                    '<i class="ri-printer-line"></i></button>' +
                  (anulado ? '' :
                  '<button type="button" class="btn btn-sm btn-soft-danger doc-anular" ' +
                          'data-codigo="' + esc(d.codigo_documento) + '" ' +
                          'data-numero="' + esc(d.numero_documento) + '" title="Anular">' +
                    '<i class="ri-close-circle-line"></i></button>') +
                '</td></tr>'
            );
        });

        var anulados = estado.documentos.filter(function (d) {
            return parseInt(d.anulado, 10) === 1;
        }).length;
        $('#d_pie').text(estado.documentos.length +
            (estado.documentos.length === 1 ? ' documento' : ' documentos') +
            (anulados > 0 ? ', ' + anulados + ' anulado(s).' : '.'));
    }

    /* ---------------------------------------------------------------------
       EL MODAL
       --------------------------------------------------------------------- */

    function nuevo() {
        estado.mascota = null;
        estado.vacunas = [];
        estado.atenciones = [];
        estado.lineas = [];

        $('#doc_titulo').text('Emitir documento');
        $('#doc_tipo').val('RECETA');
        $('#doc_codmasc').val('');
        $('#doc_masc_buscar').val('');
        $('#doc_masc_resultados').empty();
        $('#doc_fecha').val(hoy_iso());
        $('#doc_vigencia').val('');
        $('#doc_diagnostico').val('');
        $('#doc_cuerpo').val('');
        $('#doc_observacion').val('');
        $('#doc_ficha').hide().empty();
        $('#doc_atencion').html('<option value="">Ninguna en particular</option>');
        $('#tabla_doc_vacunas tbody').empty();
        aviso('');

        pintar_lineas();
        ajustar_por_tipo();

        $('#modaldoc').modal('show');
    }

    /* Cada tipo de documento pide cosas distintas. Mostrar los bloques que no
       aplican invita a cargarlos y despues el papel sale con datos que no
       van. */
    function ajustar_por_tipo() {
        var t = $('#doc_tipo').val();

        $('#doc_bloque_receta').toggle(t === 'RECETA');
        $('#doc_bloque_vacunas').toggle(t === 'CERT_VACUNACION');
        $('#doc_bloque_vigencia').toggle(t === 'CERT_SALUD' || t === 'CONSTANCIA');

        if (t !== 'CERT_SALUD' && t !== 'CONSTANCIA') { $('#doc_vigencia').val(''); }

        /* Un certificado de salud sin vigencia no sirve para viajar: se
           propone un mes, que es lo habitual. Se puede cambiar. */
        if (t === 'CERT_SALUD' && !$('#doc_vigencia').val()) {
            var p = ($('#doc_fecha').val() || hoy_iso()).split('-');
            var d = new Date(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10));
            d.setMonth(d.getMonth() + 1);
            $('#doc_vigencia').val(d.getFullYear() + '-' +
                ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2));
        }

        proponer_texto();
    }

    /* El texto se PROPONE, no se impone: queda editable, y lo que quede en la
       caja es exactamente lo que se imprime y se guarda. */
    function proponer_texto() {
        var t = $('#doc_tipo').val();
        var m = estado.mascota;

        if (!m) { return; }
        if ($('#doc_cuerpo').data('tocado')) { return; }

        var quien = m.nommasc + ', ' + (m.nombre_especie || 'animal').toLowerCase() +
                    (m.nombre_raza ? ' raza ' + m.nombre_raza : '') +
                    ', ' + sexo_texto(m.sexo) + ', de ' + edad_texto(m.edad_meses) +
                    (m.peso_actual ? ', ' + m.peso_actual + ' kg' : '') +
                    (m.microchip ? ', microchip ' + m.microchip : '');

        var duenio = m.nomclie ? (' propiedad de ' + m.nomclie +
                     (m.documento ? ' (doc. ' + m.documento + ')' : '')) : '';

        var texto = '';

        if (t === 'RECETA') {
            texto = 'Para ' + quien + duenio + '.';
        } else if (t === 'CERT_VACUNACION') {
            texto = 'Se certifica que ' + quien + duenio +
                    ' tiene aplicadas las vacunas y desparasitaciones que se detallan.';
        } else if (t === 'CERT_SALUD') {
            texto = 'Se certifica que ' + quien + duenio +
                    ' fue examinado en el día de la fecha y se encuentra clínicamente sano, ' +
                    'sin signos de enfermedad infectocontagiosa, en condiciones de viajar.';
        } else {
            texto = 'Se deja constancia respecto de ' + quien + duenio + '.';
        }

        $('#doc_cuerpo').val(texto);
    }

    /* ---------------------------------------------------------------------
       BUSCAR LA MASCOTA
       --------------------------------------------------------------------- */

    var timerMasc = null;

    function buscar_mascotas() {
        var q = $('#doc_masc_buscar').val();
        if (!q || q.length < 2) { $('#doc_masc_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_mascotas', { q: q }).done(function (r) {
            var $c = $('#doc_masc_resultados').empty();
            if (!r || !r.success || !r.mascotas || r.mascotas.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.mascotas.forEach(function (m) {
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(m.nommasc) + '</b> ' +
                          '<span class="text-muted">' + esc(m.nombre_especie || '') +
                          (m.nombre_raza ? ' · ' + esc(m.nombre_raza) : '') + '</span><br>' +
                          '<small>' + esc(m.nomclie || 'sin dueño cargado') +
                          (m.telclie ? ' · ' + esc(m.telclie) : '') +
                          (parseInt(m.fallecida, 10) === 1 ? ' · <b>FALLECIDA</b>' : '') + '</small>')
                    .on('click', function () { elegir_mascota(m); })
                    .appendTo($c);
            });
        });
    }

    function elegir_mascota(m) {
        estado.mascota = m;
        $('#doc_codmasc').val(m.codmasc);
        $('#doc_masc_buscar').val(m.nommasc + ' — ' + (m.nomclie || ''));
        $('#doc_masc_resultados').empty();
        $('#doc_cuerpo').data('tocado', false);

        if (parseInt(m.fallecida, 10) === 1) {
            aviso('Esa mascota está marcada como fallecida. Revisá que sea la correcta.', 'warning');
        } else {
            aviso('');
        }

        cargar_datos(m.codmasc);
    }

    function cargar_datos(codmasc) {
        $.getJSON(API + '?op=datos', { codmasc: codmasc }).done(function (r) {
            if (!r || !r.success) { return; }

            estado.clinica    = r.clinica || null;
            estado.vacunas    = r.vacunas || [];
            estado.atenciones = r.atenciones || [];
            if (r.ficha) { estado.mascota = $.extend({}, estado.mascota, r.ficha); }

            pintar_ficha();
            pintar_atenciones();
            pintar_vacunas();
            proponer_texto();

            /* PONER_AQUI es la marca de "todavia no se cargo" que usa todo el
               sistema; preguntar solo si esta vacio dejaba pasar el aviso y
               el papel salia con PONER_AQUI impreso donde va el nombre. */
            var nom = estado.clinica ? $.trim(estado.clinica.clinica_nombre || '') : '';
            if (estado.clinica && (nom === '' || nom.toUpperCase() === 'PONER_AQUI')) {
                aviso('Faltan los datos de la veterinaria en Configuración: el encabezado del papel va a salir vacío.', 'warning');
            }
        });
    }

    function pintar_ficha() {
        var m = estado.mascota;
        if (!m) { $('#doc_ficha').hide(); return; }

        $('#doc_ficha').html(
            '<div class="dato"><small>Mascota</small><b>' + esc(m.nommasc) + '</b></div>' +
            '<div class="dato"><small>Especie y raza</small>' + esc(m.nombre_especie || '—') +
              (m.nombre_raza ? ' · ' + esc(m.nombre_raza) : '') + '</div>' +
            '<div class="dato"><small>Sexo</small>' + sexo_texto(m.sexo) + '</div>' +
            '<div class="dato"><small>Edad</small>' + edad_texto(m.edad_meses) + '</div>' +
            '<div class="dato"><small>Peso</small>' + (m.peso_actual ? m.peso_actual + ' kg' : '—') + '</div>' +
            '<div class="dato"><small>Microchip</small>' + esc(m.microchip || '—') + '</div>' +
            '<div class="dato"><small>Dueño</small>' + esc(m.nomclie || '—') + '</div>' +
            '<div class="dato"><small>Documento</small>' + esc(m.documento || '—') + '</div>'
        ).show();
    }

    function pintar_atenciones() {
        var $s = $('#doc_atencion').html('<option value="">Ninguna en particular</option>');
        estado.atenciones.forEach(function (a) {
            $s.append('<option value="' + esc(a.codigo_atencion) + '">' +
                      esc(a.numero_atencion) + ' — ' + fecha_corta(a.fecha) +
                      (a.motivo ? ' — ' + esc(a.motivo) : '') + '</option>');
        });
    }

    function pintar_vacunas() {
        var $b = $('#tabla_doc_vacunas tbody').empty();

        /* SOLO HASTA LA FECHA DEL DOCUMENTO.

           El papel lista lo aplicado hasta la fecha del certificado -lo hace
           buscar_documento_clinico con "ap.fecha <= d.fecha"- pero esta
           vista previa mostraba TODAS las aplicaciones de la mascota. Con un
           certificado con fecha atrasada, la pantalla mostraba una vacuna
           que el papel no iba a tener. Lo que se ve antes de emitir tiene
           que ser lo que sale impreso. */
        var hasta = $('#doc_fecha').val() || hoy_iso();
        var visibles = estado.vacunas.filter(function (v) {
            return String(v.fecha).substring(0, 10) <= hasta;
        });
        var fuera = estado.vacunas.length - visibles.length;

        if (visibles.length === 0) {
            $b.append('<tr><td colspan="6" class="text-center text-muted py-3">' +
                      (estado.vacunas.length === 0
                        ? 'Esta mascota no tiene nada aplicado: el certificado saldría vacío.'
                        : 'No tiene nada aplicado hasta esa fecha: el certificado saldría vacío.') +
                      '</td></tr>');
            $('#doc_pie_vacunas').text(estado.vacunas.length === 0
                ? 'Sin aplicaciones cargadas.'
                : fuera + ' aplicación(es) quedan fuera por ser posteriores a la fecha del documento.');
            return;
        }

        visibles.forEach(function (v) {
            var clase = v.situacion === 'ATRASADA' ? 'txt-vencido'
                      : (v.situacion === 'LE TOCA HOY' ? 'txt-porvenc' : '');
            $b.append('<tr>' +
                '<td>' + esc(v.nombre_tipo_vacuna) + '</td>' +
                '<td>' + esc(v.clase) + '</td>' +
                '<td>' + fecha_corta(v.fecha) + '</td>' +
                '<td>' + esc(v.dosis_numero || '') + '</td>' +
                '<td>' + (v.proxima_fecha ? fecha_corta(v.proxima_fecha) : '—') +
                  ' <span class="' + clase + '">' + esc(v.situacion) + '</span></td>' +
                '<td>' + esc(v.numero_lote || '—') + '</td></tr>');
        });

        $('#doc_pie_vacunas').text(visibles.length +
            (visibles.length === 1 ? ' aplicación' : ' aplicaciones') +
            ' al ' + fecha_corta(hasta) + ', que es lo que va a salir impreso.' +
            (fuera > 0
              ? ' Hay ' + fuera + ' posterior(es) a esa fecha que no entran.'
              : ''));
    }

    /* ---------------------------------------------------------------------
       LAS LINEAS DE LA RECETA
       --------------------------------------------------------------------- */

    function agregar_linea() {
        estado.lineas.push({ descripcion: '', dosis: '', frecuencia: '', duracion: '', indicaciones: '' });
        pintar_lineas();
        $('#tabla_doc_lineas tbody tr:last input:first').focus();
    }

    function pintar_lineas() {
        var $b = $('#tabla_doc_lineas tbody').empty();

        estado.lineas.forEach(function (l, i) {
            $b.append('<tr data-i="' + i + '">' +
                '<td><input type="text" class="form-control form-control-sm l-desc" maxlength="200" ' +
                    'value="' + esc(l.descripcion) + '" placeholder="Amoxicilina 500 mg"></td>' +
                '<td><input type="text" class="form-control form-control-sm l-dosis" maxlength="100" ' +
                    'value="' + esc(l.dosis) + '" placeholder="1 comprimido"></td>' +
                '<td><input type="text" class="form-control form-control-sm l-frec" maxlength="100" ' +
                    'value="' + esc(l.frecuencia) + '" placeholder="cada 12 horas"></td>' +
                '<td><input type="text" class="form-control form-control-sm l-dur" maxlength="100" ' +
                    'value="' + esc(l.duracion) + '" placeholder="por 7 días"></td>' +
                '<td><input type="text" class="form-control form-control-sm l-ind" maxlength="255" ' +
                    'value="' + esc(l.indicaciones) + '" placeholder="con comida"></td>' +
                '<td class="text-center"><button type="button" class="btn btn-sm btn-soft-danger l-quitar">' +
                    '<i class="ri-delete-bin-line"></i></button></td></tr>');
        });

        $('#doc_pie_lineas').text(estado.lineas.length === 0
            ? 'Todavía no cargaste nada. Una receta necesita al menos un medicamento.'
            : estado.lineas.length + (estado.lineas.length === 1 ? ' medicamento.' : ' medicamentos.'));
    }

    function leer_lineas() {
        var salida = [];
        $('#tabla_doc_lineas tbody tr').each(function () {
            var $t = $(this);
            var d = $.trim($t.find('.l-desc').val() || '');
            if (d === '') { return; }   // una linea sin medicamento no se manda
            salida.push({
                descripcion:  d,
                dosis:        $.trim($t.find('.l-dosis').val() || ''),
                frecuencia:   $.trim($t.find('.l-frec').val() || ''),
                duracion:     $.trim($t.find('.l-dur').val() || ''),
                indicaciones: $.trim($t.find('.l-ind').val() || '')
            });
        });
        return salida;
    }

    /* ---------------------------------------------------------------------
       EMITIR
       --------------------------------------------------------------------- */

    function guardar() {
        var tipo = $('#doc_tipo').val();
        var codmasc = $('#doc_codmasc').val();

        if (!codmasc) { aviso('Elegí la mascota.', 'danger'); return; }

        var lineas = tipo === 'RECETA' ? leer_lineas() : [];

        if (tipo === 'RECETA' && lineas.length === 0) {
            aviso('Una receta necesita al menos un medicamento.', 'danger');
            return;
        }

        var $btn = $('#doc_btn_guardar').prop('disabled', true).text('Emitiendo…');

        $.post(API + '?op=guardar', {
            csrf: csrf(),
            tipo: tipo,
            codmasc: codmasc,
            codigo_atencion: $('#doc_atencion').val(),
            codigo_veterinario: $('#doc_vet').val(),
            fecha: $('#doc_fecha').val(),
            diagnostico: $('#doc_diagnostico').val(),
            cuerpo: $('#doc_cuerpo').val(),
            vigencia_hasta: $('#doc_vigencia').val(),
            observacion: $('#doc_observacion').val(),
            lineas: lineas.length > 0 ? JSON.stringify(lineas) : ''
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) {
                aviso((r && r.error) || 'No se pudo emitir el documento.', 'danger');
                return;
            }
            $('#modaldoc').modal('hide');
            listar();
            /* Se abre la impresion enseguida: el papel es el motivo por el
               que alguien entro a esta pantalla. */
            imprimir(r.documento.numero_documento);
        })
        .fail(function (x) {
            var m = 'No se pudo emitir el documento.';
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
            $.post(API + '?op=anular', { csrf: csrf(), codigo_documento: codigo, motivo: motivo },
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
                text: 'El documento deja de figurar. Si ya se lo llevó el dueño, ese papel queda sin validez.',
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
        $.getJSON(API + '?op=veterinarios').done(function (r) {
            if (!r || !r.success) { return; }
            estado.veterinarios = r.veterinarios || [];
            var $s = $('#doc_vet').html('<option value="">—</option>');
            estado.veterinarios.forEach(function (v) {
                $s.append('<option value="' + esc(v.codusu) + '">' + esc(v.nomusu) +
                          (v.matricula ? ' (' + esc(v.matricula) + ')' : '') + '</option>');
            });
        });

        $('#d_ver').on('click', listar);
        $('#d_nuevo').on('click', nuevo);
        $('#d_tipo, #d_desde, #d_hasta, #d_estado').on('change', listar);
        $('#d_texto').on('keyup', function (e) { if (e.which === 13) { listar(); } });

        $('#tabla_doc').on('click', '.doc-imprimir', function () {
            imprimir($(this).data('numero'));
        });
        $('#tabla_doc').on('click', '.doc-anular', function () {
            anular($(this).data('codigo'), $(this).data('numero'));
        });

        $('#doc_tipo').on('change', ajustar_por_tipo);
        /* La fecha tambien cambia QUE vacunas entran en el certificado, no
           solo el texto que se propone. */
        $('#doc_fecha').on('change', function () { ajustar_por_tipo(); pintar_vacunas(); });

        $('#doc_masc_buscar').on('keyup', function () {
            clearTimeout(timerMasc);
            timerMasc = setTimeout(buscar_mascotas, 250);
        });

        /* Si el usuario escribio el texto, no se le pisa cuando cambia de
           tipo o de mascota. */
        $('#doc_cuerpo').on('input', function () { $(this).data('tocado', true); });

        $('#doc_btn_linea').on('click', agregar_linea);
        $('#tabla_doc_lineas').on('click', '.l-quitar', function () {
            var i = parseInt($(this).closest('tr').data('i'), 10);
            /* Se leen las lineas ANTES de sacar la fila: si no, se pierde lo
               que el usuario escribio en las demas. */
            estado.lineas = leer_lineas_con_vacias();
            estado.lineas.splice(i, 1);
            pintar_lineas();
        });

        /* EL BOTON DE EMITIR.

           Faltaba esta linea, y por eso no se podia emitir NI UN documento:
           guardar() estaba escrita y completa, pero nada la llamaba. El
           boton es type="button", asi que tampoco mandaba el formulario:
           apretarlo no hacia absolutamente nada, sin error ni cartel ni
           entrada en la consola. */
        $('#doc_btn_guardar').on('click', guardar);

        $('#modaldoc').on('hidden.bs.modal', function () {
            $('#doc_cuerpo').data('tocado', false);
        });

        listar();
    }

    /* Como leer_lineas() pero conserva las vacias: hace falta para que al
       borrar la linea 2 no se caigan las que estaban a medio escribir. */
    function leer_lineas_con_vacias() {
        var salida = [];
        $('#tabla_doc_lineas tbody tr').each(function () {
            var $t = $(this);
            salida.push({
                descripcion:  $.trim($t.find('.l-desc').val() || ''),
                dosis:        $.trim($t.find('.l-dosis').val() || ''),
                frecuencia:   $.trim($t.find('.l-frec').val() || ''),
                duracion:     $.trim($t.find('.l-dur').val() || ''),
                indicaciones: $.trim($t.find('.l-ind').val() || '')
            });
        });
        return salida;
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { DOC.init(); });
