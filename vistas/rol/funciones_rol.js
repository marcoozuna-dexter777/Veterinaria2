/* =========================================================================
   ROLES - pantalla

   Mismos arreglos que en usuarios: se mira la respuesta del servidor antes
   de festejar, el codigo se setea cuando llega la respuesta y no antes, y
   los errores se muestran en vez de quedar en la consola.

   El caso de los roles era peor que el de los usuarios: EliminarRol hacia
   DELETE fisico sobre una tabla con cinco claves foraneas apuntandola, asi
   que el borrado fallaba casi siempre. Como la pantalla decia "Registro
   Eliminado" igual, los roles de prueba nunca se pudieron sacar; por eso
   siguen ahi los tres 'fgdgd'. Ahora la baja es logica y funciona.
   ========================================================================= */

var URL_ROL = "../../controladores/rol.php";
var CACHE_ESTADOS = null;

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

/* =========================================================================
   LA BARRA DE LA GRILLA, EN UN SOLO LUGAR

   Esto NO puede correr una sola vez al cargar la pagina.

   funcionesfiltro.js rearma la tabla ENTERA cada vez que se
   filtra y cada vez que se limpia el filtro: llama a $('#tabla_datos')
   .DataTable({...}) de nuevo, con su propia configuracion. Al hacerlo
   DataTables tira el contenedor .dt-buttons y lo vuelve a crear, asi que el
   menu "Opciones" -con Insertar Campos y Exportar a- desaparecia, y en su
   lugar volvian los tres botones sueltos Copiar / Excel / CSV que ese
   archivo trae escritos adentro.

   El sintoma: la pantalla arrancaba bien y se rompia recien despues de
   tocar el filtro. Por eso al mirarla recien cargada parecia estar
   arreglada.

   La solucion es engancharse a `init.dt`, que DataTables dispara CADA VEZ
   que la tabla se inicializa, venga de donde venga. Asi no hay que tocar
   los call sites ni acordarse de llamar a esto en cada init nuevo.
   ========================================================================= */

/* Los botones de verdad, escondidos. Los usa tanto el init de este archivo
   como los dos de funcionesfiltro.js. */
var BOTONES_EXPORTAR_ROL = [
    {
        extend: 'excelHtml5',
        title: 'Roles',
        className: 'd-none',
        attr: { id: 'btnExcelRoles' },
        exportOptions: { columns: ':not(:last-child)' }
    },
    {
        extend: 'csvHtml5',
        title: 'Roles',
        className: 'd-none',
        attr: { id: 'btnCsvRoles' },
        exportOptions: { columns: ':not(:last-child)' }
    }
];

function barraDeOpciones() {

    /* Si la tabla se rearmo, el contenedor es nuevo y esta vacio; pero si
       alguna vez se llamara dos veces sobre el mismo, habria dos menus con
       los mismos id. Se saca el anterior antes de poner el nuevo. */
    $('.dt-buttons .dropdown').remove();

    $('.dt-buttons').append(
        '<div class="dropdown d-inline-block ms-2">' +
        '  <button class="dt-button buttons-html5 btn btn-light btn-sm dropdown-toggle" type="button"' +
        '          id="btnOpciones" data-bs-toggle="dropdown" aria-expanded="false"' +
        '          data-bs-auto-close="outside"' +
        '          style="font-size:14px; padding:6px 12px; height:40px;">Opciones</button>' +
        '  <ul class="dropdown-menu">' +
        '    <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>' +
        '    <li><hr class="dropdown-divider"></li>' +
        '    <li class="submenu-exportar">' +
        '      <a class="dropdown-item dropdown-toggle" href="#" id="abrirExportar"' +
        '         aria-expanded="false">Exportar a</a>' +
        '      <ul class="dropdown-menu">' +
        '        <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>' +
        '        <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>' +
        '      </ul>' +
        '    </li>' +
        '  </ul>' +
        '</div>');

    /* ---------------------------------------------------------------------
       EL SUBMENU "EXPORTAR A"

       Bootstrap 5 NO trae menus anidados, y NINGUNA hoja de estilos del
       proyecto define .dropdown-submenu -se comprobo contra bootstrap.min.css,
       app.min.css, icons.min.css y custom.min.css-. Por eso el "Exportar a"
       que arma vistas/Clases/Listar.js en los modulos nuevos esta en el HTML
       pero no se abre: el <ul> de adentro se queda sin la clase .show y
       ademas sin posicionar.

       Aca se resuelven las dos cosas: el estilo, que se inyecta una sola vez
       y con nombre propio para no tocar a nadie mas, y el clic, que abre el
       submenu a mano.
       --------------------------------------------------------------------- */
    if (!document.getElementById('estilo-submenu-exportar')) {
        $('head').append(
            '<style id="estilo-submenu-exportar">' +
            '.submenu-exportar { position: relative; }' +
            '.submenu-exportar > .dropdown-menu { top: 0; left: 100%; margin-top: -.5rem; }' +
            '@media (max-width: 575.98px) {' +
            '  .submenu-exportar > .dropdown-menu { position: static; left: auto;' +
            '    margin-top: 0; border: 0; padding-left: 1rem; }' +
            '}' +
            '</style>');
    }

    /* DOS COSAS MANTIENEN ABIERTO EL MENU DE ARRIBA, y hacen falta las dos:

       1. data-bs-auto-close="outside" en el boton Opciones. Por defecto
          Bootstrap cierra el menu con CUALQUIER clic adentro, asi que el
          submenu se abria y se cerraba en el mismo clic.

       2. El handler va atado DIRECTO al elemento, no delegado en document.
          Delegado corre cuando el evento YA llego a document, que es donde
          escucha Bootstrap: el stopPropagation llegaba tarde y no servia de
          nada. Se vio en la prueba: el submenu quedaba con .show pero con
          tamano cero, porque su menu padre ya se habia cerrado. */
    $('#abrirExportar').on('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        var sub = $(this).next('.dropdown-menu');
        sub.toggleClass('show');
        $(this).attr('aria-expanded', sub.hasClass('show') ? 'true' : 'false');
    });

    /* Cerrar todo cuando ya se eligio algo. Con auto-close="outside" el menu
       no se cierra solo, y quedaria abierto tapando la grilla. */
    function cerrarOpciones() {
        $('.submenu-exportar > .dropdown-menu').removeClass('show');
        $('#abrirExportar').attr('aria-expanded', 'false');
        var boton = document.getElementById('btnOpciones');
        if (boton && window.bootstrap && bootstrap.Dropdown) {
            bootstrap.Dropdown.getOrCreateInstance(boton).hide();
        }
    }

    /* Al cerrarse el menu principal el submenu tiene que quedar cerrado: si
       no, la proxima vez que se abra Opciones aparece ya desplegado.

       VA UNA SOLA VEZ. Este handler cuelga de document, que no se rearma
       nunca; sin la guarda se acumularia uno por cada vez que se rehace la
       tabla -o sea uno por cada filtrada-, todos haciendo lo mismo. */
    if (!window.__submenuExportarEnganchado) {
        window.__submenuExportarEnganchado = true;
        $(document).on('hidden.bs.dropdown', function () {
            $('.submenu-exportar > .dropdown-menu').removeClass('show');
            $('#abrirExportar').attr('aria-expanded', 'false');
        });
    }

    /* Los dos botones de verdad estan escondidos en la barra. Esto les pasa
       el clic. */
    $('#exportExcel').on('click', function (e) {
        e.preventDefault();
        $('#btnExcelRoles').click();
        cerrarOpciones();
    });

    $('#exportCsv').on('click', function (e) {
        e.preventDefault();
        $('#btnCsvRoles').click();
        cerrarOpciones();
    });

    /* Insertar Campos lo maneja vistas/html/modulos.js; aca solo se cierra el
       menu, que con auto-close="outside" se quedaria abierto detras del modal. */
    $('#btn-insert').on('click', cerrarOpciones);

}

/* CADA vez que se inicializa la tabla, no solo la primera. */
$(document).on('init.dt', function (e, settings) {
    if (settings && settings.nTable && settings.nTable.id === 'tabla_datos') {
        barraDeOpciones();
    }
});


$(document).ready(function () {

    $.fn.dataTable.ext.errMode = 'none';

    $('#tabla_datos').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
        "ordering": false,
        "searching": false,
        /* LA BARRA DE LA GRILLA

           Copiar NO esta: copia la tabla al portapapeles sin dejar rastro y
           no sirve para nada que Excel no haga mejor.

           Excel y CSV SI estan, pero ESCONDIDOS (`className: 'd-none'`): se
           disparan desde el menu "Opciones -> Exportar a" que se arma mas
           abajo. Es el mismo arreglo que usa vistas/Clases/Listar.js en los
           modulos nuevos, y deja la barra con un solo control en vez de
           cuatro botones sueltos.

           exportOptions deja afuera la ULTIMA columna, que es la de botones:
           sin eso, en el Excel aparece el <button> entero como texto.

           `buttons` NO puede ser un arreglo vacio ni faltar: la extension
           crea el contenedor .dt-buttons y de ahi cuelga todo el menu. */
        buttons: BOTONES_EXPORTAR_ROL,
        "ajax": {
            url: URL_ROL + "?op=listar",
            type: "post",
            error: function (xhr) {
                alertaError(xhr.status === 401
                    ? "Tu sesión expiró. Volvé a entrar."
                    : "No se pudo leer el listado de roles.");
            }
        },
        "destroy": true,
        "responsive": true,
        "bInfo": true,
        "paging": (typeof window.esModulos !== 'undefined' && window.esModulos) ? false : true,
        "iDisplayLength": 10,
        "order": [[0, "desc"]],
        /* =================================================================
           LA COLUMNA QUE ABRE EL REGISTRO

           Ya no hay botones de Editar ni de Eliminar en la grilla: el
           registro se abre haciendo clic en su nombre, como en Clientes, y
           la baja esta adentro del modal. Una columna de botones por accion
           se come el ancho de la pantalla y obliga a mandar HTML en cada
           fila del JSON.

           El codigo sale de la columna 0, que es la primera que devuelve
           `listar`. La 1 es el nombre.

           type !== 'display' devuelve el dato crudo: si no, la exportacion a
           Excel y CSV se lleva la etiqueta <a> adentro de la celda.
           ================================================================= */
        "columnDefs": [{
            targets: 1,
            render: function (data, type, row) {
                if (type !== 'display') { return data; }
                var cod = (row && row[0] !== undefined && row[0] !== null) ? String(row[0]) : '';
                return '<a href="#" class="abrir-registro" data-id="'
                     + cod.replace(/&/g, '&amp;').replace(/"/g, '&quot;') + '">'
                     + escapar(data) + '</a>';
            }
        }],
        "language": {
            "sProcessing":     "Procesando...",
            "sLengthMenu":     "Mostrar _MENU_ registros",
            "sZeroRecords":    "No se encontraron resultados",
            "sEmptyTable":     "Ningún dato disponible en esta tabla",
            "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
            "sInfoPostFix":    "",
            "sUrl":            "",
            "sInfoThousands":  ",",
            "sLoadingRecords": "Cargando...",
            "oPaginate": {
                "sFirst": "Primero", "sLast": "Último",
                "sNext": "Siguiente", "sPrevious": "Anterior"
            }
        }
    });


    /* Llamada DIRECTA, ademas del enganche a `init.dt` de arriba.

       `init.dt` se dispara cuando la tabla TERMINA de inicializarse, y con
       serverSide eso incluye la primera carga de datos. Si ese primer ajax
       falla -sesion vencida, por ejemplo- el evento no llega nunca y la
       pantalla se queda sin el menu Opciones, que es justo cuando mas falta
       hace poder exportar o mirar la configuracion.

       barraDeOpciones() borra el menu anterior antes de poner el nuevo, asi
       que llamarla dos veces no duplica nada. */
    barraDeOpciones();

    $("#rol_form").on("submit", guardar);
});


function mostrarError(texto) {
    var caja = $("#rol_error");
    if (caja.length) { caja.removeClass("d-none").text(texto); }
    else { alertaError(texto); }
}
function limpiarError() { $("#rol_error").addClass("d-none").text(''); }
function alertaError(texto) { swalEnModal({ title: 'Roles', text: texto, icon: 'error' }); }

function comoJson(data) {
    if (typeof data === 'string') {
        try { return JSON.parse(data); } catch (e) { return null; }
    }
    return data;
}

function errorDe(xhr, porDefecto) {
    var r = comoJson(xhr.responseText);
    if (r && r.error) { return r.error; }
    if (xhr.status === 401) { return "Tu sesión expiró. Volvé a entrar."; }
    return porDefecto;
}

function escapar(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}

function cargarEstados(cuandoEsteListo) {
    if (CACHE_ESTADOS) { cuandoEsteListo(); return; }

    $.getJSON(URL_ROL + "?op=combos")
        .done(function (r) {
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudieron leer los estados.");
                return;
            }
            CACHE_ESTADOS = r.estados;

            var opciones = ['<option value="">Seleccioná un estado</option>'];
            $.each(r.estados, function (i, e) {
                opciones.push('<option value="' + e.codesta + '">' + escapar(e.nomesta) + '</option>');
            });
            $("#codesta").html(opciones.join(''));
            cuandoEsteListo();
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudieron leer los estados."));
        });
}


$(document).on("click", "#btnnuevo", function () {
    cargarEstados(function () {
        limpiarError();
        $("#rol_form")[0].reset();
        $("#codrol").val('');                  /* vacio = alta */
        $("#rol_en_uso").text('');
        $("#btnbaja").addClass("d-none").removeData("id");
        $("#lbltitulo").text("Nuevo rol");
        $("#modalrol").modal("show");
    });
});

function editar(codrol) {
    cargarEstados(function () {
        $.getJSON(URL_ROL + "?op=buscar", { codrol: codrol })
            .done(function (data) {
                if (!data || data.error) {
                    alertaError((data && data.error) || "No se pudo abrir el rol.");
                    return;
                }

                limpiarError();
                $("#rol_form")[0].reset();

                /* Se setea despues de recibir la respuesta. La version
                   anterior ponia $('#codrol').val('0') abajo del $.post, o
                   sea antes de que llegara, y toda edicion creaba un rol
                   nuevo: por eso hay tres 'fgdgd'. */
                $("#codrol").val(data.codrol);
                $("#nomrol").val(data.nomrol);
                $("#descripcion").val(data.descripcion || '');
                $("#codesta").val(data.codesta || '');

                var cuantos = parseInt(data.usuarios_con_el_rol, 10) || 0;
                $("#rol_en_uso").text(cuantos === 0
                    ? "Ningún usuario tiene este rol."
                    : (cuantos === 1 ? "1 usuario tiene este rol."
                                     : cuantos + " usuarios tienen este rol."));

                $("#btnbaja").removeClass("d-none").data("id", codrol);
                $("#lbltitulo").text("Editar rol");
                $("#modalrol").modal("show");
            })
            .fail(function (xhr) {
                alertaError(errorDe(xhr, "No se pudo abrir el rol."));
            });
    });
}

function guardar(e) {
    e.preventDefault();
    limpiarError();

    var boton = $("#btnguardar");
    boton.prop("disabled", true);

    $.ajax({
        url: URL_ROL + "?op=guardar",
        type: "POST",
        dataType: "json",
        data: new FormData($("#rol_form")[0]),
        contentType: false,
        processData: false
    })
    .done(function (r) {
        if (!r || !r.success) {
            mostrarError((r && r.error) || "No se pudo guardar el rol.");
            return;
        }
        $("#modalrol").modal("hide");
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        swal.fire({
            title: 'Roles',
            text: r.era_alta ? 'Rol creado.' : 'Cambios guardados.',
            icon: 'success'
        });
    })
    .fail(function (xhr) {
        mostrarError(errorDe(xhr, "No se pudo guardar el rol. No se guardó nada."));
    })
    .always(function () { boton.prop("disabled", false); });
}

function eliminar(codrol) {
    swalEnModal({
        title: "Dar de baja",
        text: "El rol deja de aparecer. Si todavía hay usuarios que lo tienen, el sistema no va a dejar.",
        icon: "warning",
        confirmButtonText: "Dar de baja",
        showCancelButton: true,
        cancelButtonText: "Cancelar"
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: URL_ROL + "?op=eliminar",
            type: "POST",
            dataType: "json",
            data: { codrol: codrol, csrf: $("input[name=csrf]").val() }
        })
        .done(function (r) {
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudo dar de baja el rol.");
                return;
            }
            $("#modalrol").modal("hide");
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            swal.fire({ title: 'Roles', text: 'Rol dado de baja.', icon: 'success' });
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudo dar de baja el rol."));
        });
    });
}


/* ------------------------------------------------------------------------
   ABRIR EL REGISTRO Y DARLO DE BAJA

   El clic va delegado sobre la tabla y no sobre cada enlace: DataTables
   vuelve a armar las filas en cada recarga y en cada cambio de pagina, y un
   handler puesto sobre los enlaces se pierde en la primera recarga.
   ------------------------------------------------------------------------ */
$(document).on("click", "#tabla_datos .abrir-registro", function (e) {
    e.preventDefault();
    editar($(this).data("id"));
});

/* El boton de baja vive en el pie del modal y solo aparece en una edicion:
   en un alta no hay nada que dar de baja todavia. */
$(document).on("click", "#btnbaja", function () {
    var cod = $(this).data("id");
    if (cod === undefined || cod === null || cod === '') { return; }
    eliminar(cod);
});

/* ------------------------------------------------------------------------
   SweetAlert COLGADO DENTRO DEL MODAL

   El boton de baja esta adentro del modal, asi que la confirmacion se abre
   con el modal abierto. Bootstrap le atrapa el foco a todo lo que quede
   fuera del modal: un SweetAlert colgado del body se ve, pero no se le puede
   dar ni a Confirmar ni a Cancelar con el teclado. Pasandole el modal como
   target queda adentro del mismo atrapa-foco y se comporta normal.
   ------------------------------------------------------------------------ */
function swalEnModal(opciones) {
    var modal = document.querySelector('#modalrol');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return swal.fire(conf);
}
