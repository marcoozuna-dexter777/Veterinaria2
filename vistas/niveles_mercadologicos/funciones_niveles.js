/* ===========================================================================
   NIVELES MERCADOLOGICOS

   familia -> categoria -> conjunto -> grupo -> sub

   La pantalla es un arbol, no una grilla. Los cinco niveles son una
   jerarquia: en una tabla plana no se ve de que cuelga cada cosa, que es
   justamente lo unico que importa cuando se clasifica un producto.

   TODO SALE DE UNA SOLA LLAMADA. controladores/niveles_mercadologicos.php?
   op=arbol devuelve los cinco niveles en una lista plana con id_nodo e
   id_padre, y jstree arma la jerarquia solo. Una llamada por nivel seria
   cinco idas y vueltas para dibujar lo mismo.
   =========================================================================== */

var URL_NIV = '../../controladores/niveles_mercadologicos.php';

/* La lista plana tal como vino del servidor. Se guarda para llenar el combo
   "Depende de" sin volver a pedirla: los niveles de arriba ya estan todos
   aca. */
var nivelesPlano = [];

var NOMBRE_NIVEL = { 1: 'Familia', 2: 'Categoría', 3: 'Conjunto',
                     4: 'Grupo',   5: 'Sub' };


/* --------------------------------------------------------------------------
   AVISOS

   Un solo lugar para los mensajes. Los errores del servidor ya vienen
   escritos para que los lea una persona -los THROW de los procedimientos
   dicen "Falta elegir de que nivel depende este", no un codigo-, asi que se
   muestran tal cual.
   -------------------------------------------------------------------------- */
function avisoNiv(texto, tipo) {
    if (window.Swal) {
        Swal.fire({
            icon: tipo || 'error',
            text: texto,
            confirmButtonColor: '#405189'
        });
    } else {
        alert(texto);
    }
}

/* El mensaje util del servidor. Si el ajax murio por sesion vencida o por
   un 500 sin cuerpo, responseJSON no existe y hay que decir algo igual. */
function errorDe(xhr, porDefecto) {
    if (xhr && xhr.responseJSON && xhr.responseJSON.error) {
        return xhr.responseJSON.error;
    }
    return porDefecto;
}


/* --------------------------------------------------------------------------
   EL ARBOL
   -------------------------------------------------------------------------- */
function cargarArbol(seleccionar) {
    $.getJSON(URL_NIV + '?op=arbol', function (resp) {

        if (!resp || !resp.success) {
            avisoNiv((resp && resp.error) || 'No se pudo leer el árbol.');
            return;
        }

        nivelesPlano = resp.niveles || [];

        var nodos = nivelesPlano.map(function (n) {
            var deBaja = !!n.fecha_baja;
            return {
                id:     n.id_nodo,
                parent: n.id_padre,
                /* El nivel va en el texto porque en un arbol de cinco
                   escalones, a simple vista, no se distingue un conjunto de
                   un grupo. */
                text:   escapar(n.nombre) +
                        ' <span class="nv-chip">' + NOMBRE_NIVEL[n.nivel] + '</span>' +
                        (deBaja ? ' <span class="nv-chip nv-chip-baja">de baja</span>' : ''),
                /* li_attr y no a_attr: la clase tiene que quedar en el <li>
                   para poder pintar la rama entera. */
                li_attr: deBaja ? { 'class': 'nv-de-baja' } : {},
                data:   { nivel: n.nivel, codigo: n.codigo, de_baja: deBaja }
            };
        });

        var $a = $('#arbol_niveles');

        if ($a.data('armado')) {
            $a.jstree(true).settings.core.data = nodos;
            $a.jstree(true).refresh();
        } else {
            $a.jstree({
                core: { data: nodos, multiple: false, themes: { dots: true, icons: true } },
                plugins: ['search', 'wholerow']
            });
            $a.data('armado', true);
        }

        $('#nv_total').text(nivelesPlano.length);

        if (seleccionar) {
            /* refresh() es asincronico: el nodo recien creado todavia no
               existe cuando esto corre, asi que se espera al evento. */
            $a.one('refresh.jstree ready.jstree', function () {
                var t = $a.jstree(true);
                t.deselect_all();
                t.select_node(seleccionar);
                /* _open_to abre todos los padres hasta el nodo, si no el
                   recien creado queda escondido adentro de una rama cerrada
                   y parece que no se guardo. */
                t._open_to(seleccionar);
            });
        }

    }).fail(function (xhr) {
        avisoNiv(errorDe(xhr, 'No se pudo leer el árbol de niveles.'));
    });
}

/* El nombre viene de la base y se mete como HTML -hace falta, por los chips
   de nivel-, asi que hay que escaparlo. Un nivel que alguien llame
   <b>Premium</b> no tiene que poder inyectar nada. */
function escapar(texto) {
    return String(texto === null || texto === undefined ? '' : texto)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;')
        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}


/* --------------------------------------------------------------------------
   EL COMBO "DEPENDE DE"

   Se llena con los niveles del escalon de arriba, que ya estan en
   nivelesPlano. Para Familia se esconde: no cuelga de nada.

   Se ofrecen SOLO los que estan vivos. Colgar algo nuevo de un padre dado de
   baja lo haria invisible en el arbol apenas se guarde.
   -------------------------------------------------------------------------- */
function llenarPadres(nivel, seleccionado) {
    var $caja  = $('#nv_padre_caja');
    var $sel   = $('#nv_padre');
    var $ayuda = $('#nv_padre_ayuda');

    nivel = parseInt(nivel, 10);

    if (!nivel || nivel === 1) {
        $caja.hide();
        $sel.prop('required', false).html('<option value="">—</option>').val('');
        return;
    }

    var padre = nivel - 1;
    var opciones = nivelesPlano.filter(function (n) {
        return parseInt(n.nivel, 10) === padre && !n.fecha_baja;
    });

    var html = '<option value="" disabled' + (seleccionado ? '' : ' selected') + '>' +
               'Seleccione ' + NOMBRE_NIVEL[padre].toLowerCase() + '</option>';

    opciones.forEach(function (n) {
        html += '<option value="' + n.codigo + '"' +
                (String(n.codigo) === String(seleccionado) ? ' selected' : '') + '>' +
                escapar(n.nombre) + '</option>';
    });

    $sel.html(html).prop('required', true);
    $caja.show();

    $ayuda.text(opciones.length
        ? 'Se muestran los ' + NOMBRE_NIVEL[padre].toLowerCase() + 's activos.'
        : 'No hay ningún ' + NOMBRE_NIVEL[padre].toLowerCase() +
          ' activo todavía. Creá uno primero.');
}

$(document).on('change', '#nv_nivel', function () {
    /* El name="nivel" vive en el hidden, no en este select: un <select>
       deshabilitado no viaja en el POST, y tener el name en los dos haria
       que el campo se mande dos veces. */
    $('#nv_nivel_oculto').val($(this).val());
    llenarPadres($(this).val(), '');
});


/* --------------------------------------------------------------------------
   ABRIR EL MODAL
   -------------------------------------------------------------------------- */
/* LA SOLAPA DE AUDITORIA SE MUESTRA SOLO CUANDO HAY ALGO QUE AUDITAR.

   En un alta los cinco campos saldrian vacios: una pestana que al tocarla no
   dice nada es ruido, y encima hace dudar de si falta cargar algo. Los demas
   modulos hacen esto mismo en actualizarPestanaAuditoria(); aca me lo habia
   olvidado y la solapa aparecia siempre.

   Esconde el BOTON, no el panel: el panel ya esta oculto porque la pestana
   activa es la primera. */
function mostrarSolapaAuditoria(mostrar) {
    var $solapa = $('#nav_nivel [data-panel="nivel-auditoria"]');

    if (mostrar) { $solapa.show(); return; }

    $solapa.hide();

    /* Si justo estaba parado en Auditoria, hay que volver a la primera: si
       no, se esconde la solapa y queda a la vista un panel sin su pestana. */
    if ($solapa.hasClass('activa')) {
        $('#nav_nivel .tab-compras').first().trigger('click');
    }
}

function limpiarForm() {
    $('#nivel_form')[0].reset();
    $('#nv_codigo').val('');
    $('#nv_nivel_oculto').val('');
    $('#nv_nivel').prop('disabled', false);
    $('#aud_fecha_alta, #aud_creada_por, #aud_fecha_modificacion, ' +
      '#aud_modificada_por, #aud_fecha_baja').val('');
    $('#btneliminar, #btnreactivar').hide();
    estadoPorDefecto('#nv_codesta');

    /* Siempre se vuelve a la primera pestana ANTES de esconder la segunda,
       asi no queda ningun panel huerfano a la vista. */
    $('#nav_nivel .tab-compras').first().trigger('click');
    mostrarSolapaAuditoria(false);
}

$(document).on('click', '#btnnuevo', function () {
    limpiarForm();
    $('#lbltitulo').text('Nuevo nivel');

    /* Si hay un nodo elegido, el alta arranca proponiendo colgar DE EL: es
       lo que uno quiere nueve de cada diez veces, y evita tener que buscar
       el padre en una lista larga. */
    var sel = $('#arbol_niveles').jstree(true)
            ? $('#arbol_niveles').jstree(true).get_selected(true)[0] : null;

    if (sel && sel.data && sel.data.nivel < 5 && !sel.data.de_baja) {
        var hijo = parseInt(sel.data.nivel, 10) + 1;
        $('#nv_nivel').val(String(hijo));
        $('#nv_nivel_oculto').val(String(hijo));
        llenarPadres(hijo, sel.data.codigo);
    } else {
        llenarPadres('', '');
    }

    /* La pestana ya la dejo en la primera limpiarForm(), y la de Auditoria
       ya quedo escondida. */
    $('#modalnivel').modal('show');
});

/* Doble clic en un nodo lo abre para editar. Un clic solo lo selecciona: en
   un arbol, el clic simple es para navegar. */
$(document).on('dblclick', '#arbol_niveles .jstree-anchor', function () {
    var t = $('#arbol_niveles').jstree(true);
    var nodo = t.get_node($(this));
    if (nodo && nodo.data) { editarNivel(nodo.data.nivel, nodo.data.codigo); }
});

$(document).on('click', '#btneditar', function () {
    var t = $('#arbol_niveles').jstree(true);
    var sel = t ? t.get_selected(true)[0] : null;
    if (!sel || !sel.data) {
        avisoNiv('Elegí primero un nivel del árbol.', 'info');
        return;
    }
    editarNivel(sel.data.nivel, sel.data.codigo);
});

function editarNivel(nivel, codigo) {
    $.getJSON(URL_NIV + '?op=mostrar&nivel=' + nivel + '&codigo=' + codigo, function (resp) {

        if (!resp || !resp.success) {
            avisoNiv((resp && resp.error) || 'No se pudo leer el nivel.');
            return;
        }

        var d = resp.nivel;

        limpiarForm();
        $('#lbltitulo').text('Editar ' + NOMBRE_NIVEL[d.nivel].toLowerCase());

        $('#nv_codigo').val(d.codigo);
        $('#nv_nombre').val(d.nombre);
        $('#nv_nivel').val(String(d.nivel));
        $('#nv_nivel_oculto').val(String(d.nivel));

        /* El nivel no se cambia despues del alta: mover una categoria a
           "familia" la dejaria sin su rama y sus conjuntos colgando de algo
           que ya no es su padre. */
        $('#nv_nivel').prop('disabled', true);

        if (d.codesta) { $('#nv_codesta').val(d.codesta); }
        llenarPadres(d.nivel, d.codigo_padre);

        $('#aud_fecha_alta').val(fechaHoraNiv(d.fecha_alta));
        $('#aud_creada_por').val(d.creado_por_nombre || '—');
        $('#aud_fecha_modificacion').val(fechaHoraNiv(d.fecha_modificacion));
        $('#aud_modificada_por').val(d.modificado_por_nombre || '—');
        $('#aud_fecha_baja').val(fechaHoraNiv(d.fecha_baja));

        /* Ahora si: es un registro existente, tiene historia que mostrar. */
        mostrarSolapaAuditoria(true);

        /* Uno u otro, nunca los dos: lo que esta vivo se da de baja, lo que
           esta de baja se reactiva. */
        if (d.fecha_baja) { $('#btnreactivar').show(); }
        else              { $('#btneliminar').show(); }

        $('#nav_nivel .tab-compras').first().trigger('click');
        $('#modalnivel').modal('show');

    }).fail(function (xhr) {
        avisoNiv(errorDe(xhr, 'No se pudo leer el nivel.'));
    });
}

function fechaHoraNiv(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}


/* --------------------------------------------------------------------------
   GUARDAR
   -------------------------------------------------------------------------- */
$(document).on('submit', '#nivel_form', function (e) {
    e.preventDefault();

    /* El select del nivel puede estar deshabilitado -en una edicion- y
       entonces no viaja. Por eso el valor se manda siempre desde el hidden,
       que se vuelve a sincronizar aca por las dudas. */
    if (!$('#nv_nivel').prop('disabled')) {
        $('#nv_nivel_oculto').val($('#nv_nivel').val());
    }

    var $b = $('#btnguardar');
    $b.prop('disabled', true);

    $.post(URL_NIV + '?op=guardar', $(this).serialize(), null, 'json')
        .done(function (resp) {
            if (!resp || !resp.success) {
                avisoNiv((resp && resp.error) || 'No se pudo guardar.');
                return;
            }
            $('#modalnivel').modal('hide');
            cargarArbol(resp.nivel + '-' + resp.codigo);
        })
        .fail(function (xhr) {
            avisoNiv(errorDe(xhr, 'No se pudo guardar. No se guardó nada.'));
        })
        .always(function () { $b.prop('disabled', false); });
});


/* --------------------------------------------------------------------------
   DAR DE BAJA

   El procedimiento rechaza la baja de un nivel que tenga hijos vivos, para
   no dejar categorias "activas" colgando de una familia que ya no esta. En
   ese caso devuelve tiene_hijos y recien ahi se ofrece la cascada, diciendo
   lo que va a pasar.
   -------------------------------------------------------------------------- */
function pedirBaja(nivel, codigo, enCascada) {
    $.post(URL_NIV + '?op=eliminar', {
        csrf: $('#nv_csrf').val(),
        nivel: nivel,
        codigo: codigo,
        en_cascada: enCascada ? '1' : '0'
    }, null, 'json')
    .done(function (resp) {

        if (resp && resp.success) {
            $('#modalnivel').modal('hide');
            cargarArbol();
            if (resp.hijos > 0) {
                avisoNiv('Se dieron de baja también ' + resp.hijos +
                         ' nivel(es) que dependían de este.', 'success');
            }
            return;
        }

        if (resp && resp.tiene_hijos && !enCascada) {
            if (window.Swal) {
                Swal.fire({
                    icon: 'warning',
                    title: 'Tiene niveles colgando',
                    text: resp.error + ' ¿Querés darlos de baja a todos?',
                    showCancelButton: true,
                    confirmButtonText: 'Sí, dar de baja todo',
                    cancelButtonText: 'No',
                    confirmButtonColor: '#d33'
                }).then(function (r) {
                    if (r.isConfirmed) { pedirBaja(nivel, codigo, true); }
                });
            } else if (confirm(resp.error + ' ¿Darlos de baja a todos?')) {
                pedirBaja(nivel, codigo, true);
            }
            return;
        }

        avisoNiv((resp && resp.error) || 'No se pudo dar de baja.');
    })
    .fail(function (xhr) {
        avisoNiv(errorDe(xhr, 'No se pudo dar de baja.'));
    });
}

$(document).on('click', '#btneliminar', function () {
    var nivel  = $('#nv_nivel_oculto').val();
    var codigo = $('#nv_codigo').val();
    if (!codigo) { return; }

    var texto = 'El nivel deja de ofrecerse, pero no se borra: los productos ' +
                'que ya estén clasificados ahí no se tocan. Se puede reactivar después.';

    if (window.Swal) {
        Swal.fire({
            icon: 'question',
            title: '¿Dar de baja este nivel?',
            text: texto,
            showCancelButton: true,
            confirmButtonText: 'Sí, dar de baja',
            cancelButtonText: 'No',
            confirmButtonColor: '#d33'
        }).then(function (r) {
            if (r.isConfirmed) { pedirBaja(nivel, codigo, false); }
        });
    } else if (confirm('¿Dar de baja este nivel? ' + texto)) {
        pedirBaja(nivel, codigo, false);
    }
});

$(document).on('click', '#btnreactivar', function () {
    var nivel  = $('#nv_nivel_oculto').val();
    var codigo = $('#nv_codigo').val();
    if (!codigo) { return; }

    $.post(URL_NIV + '?op=reactivar', {
        csrf: $('#nv_csrf').val(), nivel: nivel, codigo: codigo
    }, null, 'json')
    .done(function (resp) {
        if (!resp || !resp.success) {
            avisoNiv((resp && resp.error) || 'No se pudo reactivar.');
            return;
        }
        $('#modalnivel').modal('hide');
        cargarArbol(nivel + '-' + codigo);
    })
    .fail(function (xhr) {
        avisoNiv(errorDe(xhr, 'No se pudo reactivar.'));
    });
});


/* --------------------------------------------------------------------------
   PESTANAS

   Mismo mecanismo que el resto de los modulos: se ocultan todos los paneles
   y se muestra el elegido. La pestana activa se marca con la clase 'activa',
   que es de donde la toma assets/css/compras.css.
   -------------------------------------------------------------------------- */
$(document).on('click', '#nav_nivel .tab-compras', function () {
    var $b = $(this);
    $('#nav_nivel .tab-compras').removeClass('activa').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $b.addClass('activa');
    $('#' + $b.data('panel')).show();
});

/* NO hay un manejador de show.bs.modal que fuerce la primera pestana.

   Lo habia puesto y era un error: se dispara DESPUES de que editarNivel()
   decidio que mostrar, asi que pisaba lo que acababa de armar. Volver a la
   primera pestana ya lo hace limpiarForm(), que corre al principio tanto en
   el alta como en la edicion. */


/* --------------------------------------------------------------------------
   BUSCAR

   El plugin 'search' de jstree filtra por texto y abre las ramas que tienen
   coincidencias. Con cinco niveles, encontrar un sub escarbando a mano es
   insufrible.

   El filtro espera 250ms: buscar en cada tecla redibuja el arbol entero.
   -------------------------------------------------------------------------- */
var relojBusqueda = null;
$(document).on('keyup', '#nv_buscar', function () {
    var texto = $(this).val();
    clearTimeout(relojBusqueda);
    relojBusqueda = setTimeout(function () {
        var t = $('#arbol_niveles').jstree(true);
        if (t) { t.search(texto); }
    }, 250);
});

$(document).on('click', '#nv_expandir',  function () { $('#arbol_niveles').jstree('open_all'); });
$(document).on('click', '#nv_contraer',  function () { $('#arbol_niveles').jstree('close_all'); });

$(function () { cargarArbol(); });
