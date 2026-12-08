/* =========================================================================
   USUARIOS - pantalla

   TRES ERRORES QUE TENIA ESTE ARCHIVO Y QUE EXPLICAN COMO QUEDO LA TABLA:

   1. eliminar() posteaba a controladores/ROL.php:

          $.post("../../controladores/rol.php?op=eliminar", {...codusu...})

      O sea que el boton de borrar un usuario intentaba borrar el ROL con ese
      numero. Y como despues mostraba "Registro Eliminado" sin mirar la
      respuesta, la pantalla decia que si pasara lo que pasara.

   2. editar() hacia esto:

          $.post(... function(data){ ... $('#codusu').val(data.codusu); });
          $('#codusu').val('0');

      La segunda linea corre ANTES que la respuesta del servidor: $.post es
      asincrono. Asi que el codigo quedaba siempre en 0, que para el
      procedimiento significa ALTA. Cada vez que alguien editaba un usuario,
      se creaba uno nuevo. De ahi salen los 17 usuarios de la tabla.

   3. guardar() mostraba "Registro Confirmado" dentro de success:, sin mirar
      el contenido de la respuesta. El controlador no devolvia nada, y el
      procedimiento hacia RAISERROR cuando faltaba permiso: la pantalla
      felicitaba igual.

   Ahora: un solo lugar decide si salio bien (el "success" del JSON), los
   errores se muestran, y el codigo se setea una sola vez y en el orden
   correcto.
   ========================================================================= */

var URL_USUARIOS = "../../controladores/usuario.php";

/* Los combos se piden una vez y se guardan: el formulario se abre muchas
   veces por sesion y los empleados y roles no cambian entre una y otra. */
var CACHE_COMBOS = null;

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

/* =========================================================================
   LA BARRA DE LA GRILLA, EN UN SOLO LUGAR

   Esto NO puede correr una sola vez al cargar la pagina.

   funciones3.js rearma la tabla ENTERA cada vez que se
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
   como los dos de funciones3.js. */
var BOTONES_EXPORTAR_USUARIOS = [
    {
        extend: 'excelHtml5',
        title: 'Usuarios',
        className: 'd-none',
        attr: { id: 'btnExcelUsuarios' },
        exportOptions: { columns: ':not(:last-child)' }
    },
    {
        extend: 'csvHtml5',
        title: 'Usuarios',
        className: 'd-none',
        attr: { id: 'btnCsvUsuarios' },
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
        $('#btnExcelUsuarios').click();
        cerrarOpciones();
    });

    $('#exportCsv').on('click', function (e) {
        e.preventDefault();
        $('#btnCsvUsuarios').click();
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
        buttons: BOTONES_EXPORTAR_USUARIOS,
        "ajax": {
            url: URL_USUARIOS + "?op=listar",
            type: "post",
            error: function (xhr) {
                mostrarError(xhr.status === 401
                    ? "Tu sesión expiró. Volvé a entrar."
                    : "No se pudo leer el listado de usuarios.");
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

           El enlace va sobre el CODIGO, la columna 0: es el dato que
           identifica al registro y el que no se repite. La 1 es el nombre
           de usuario, que se lee pero no se toca.

           type !== 'display' devuelve el dato crudo: si no, la exportacion a
           Excel y CSV se lleva la etiqueta <a> adentro de la celda.
           ================================================================= */
        "columnDefs": [{
            targets: 0,
            render: function (data, type) {
                if (type !== 'display') { return data; }
                var cod = (data === null || data === undefined) ? '' : String(data);
                return '<a href="#" class="abrir-registro" data-id="'
                     + cod.replace(/&/g, '&amp;').replace(/"/g, '&quot;') + '">'
                     + escapar(cod) + '</a>';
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

    $("#usuario_form").on("submit", guardar);

    /* La matricula solo tiene sentido si es veterinario. Deshabilitada
       ademas de vacia: un campo que no se puede usar tiene que verse asi. */
    $("#es_veterinario").on("change", function () {
        var esVet = $(this).is(":checked");
        $("#matricula").prop("disabled", !esVet).prop("required", esVet);
        if (!esVet) { $("#matricula").val(''); }
    });
});


/* ------------------------------------------------------------------------
   MENSAJES
   ------------------------------------------------------------------------ */
function mostrarError(texto) {
    var caja = $("#usuario_error");
    if (caja.length) { caja.removeClass("d-none").text(texto); }
    else { swal.fire({ title: 'Usuarios', text: texto, icon: 'error' }); }
}

function limpiarError() { $("#usuario_error").addClass("d-none").text(''); }

/* Un error que llega fuera del formulario -al listar o al eliminar- se
   muestra como alerta, porque la caja del formulario esta cerrada. */
function alertaError(texto) {
    swalEnModal({ title: 'Usuarios', text: texto, icon: 'error' });
}

/* jQuery entrega el JSON ya parseado cuando el servidor manda el
   Content-Type correcto, pero si el controlador muere antes de mandarlo
   llega texto suelto. Esto cubre los dos casos sin reventar. */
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


/* ------------------------------------------------------------------------
   COMBOS
   ------------------------------------------------------------------------ */
function cargarCombos(cuandoEsteListo) {
    if (CACHE_COMBOS) { cuandoEsteListo(CACHE_COMBOS); return; }

    $.getJSON(URL_USUARIOS + "?op=combos")
        .done(function (r) {
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudieron leer los empleados y roles.");
                return;
            }
            CACHE_COMBOS = r;

            var opciones = ['<option value="">— sin empleado —</option>'];
            $.each(r.empleados, function (i, e) {
                opciones.push('<option value="' + e.codemp + '">' + escapar(e.nombre) + '</option>');
            });
            $("#codemp").html(opciones.join(''));

            var casillas = [];
            $.each(r.roles, function (i, rol) {
                casillas.push(
                    '<div class="col-md-6"><div class="form-check">' +
                    '<input class="form-check-input rol-check" type="checkbox" name="roles[]" ' +
                    'value="' + rol.codrol + '" id="rol_' + rol.codrol + '">' +
                    '<label class="form-check-label" for="rol_' + rol.codrol + '">' +
                    escapar(rol.nomrol) + '</label></div></div>');
            });
            $("#lista_roles").html(casillas.join('') ||
                '<div class="col-12 text-danger">No hay ningún rol cargado. Creá uno primero.</div>');

            cuandoEsteListo(r);
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudieron leer los empleados y roles."));
        });
}

/* El nombre de un empleado o de un rol puede tener < o &. Sin escapar, eso
   se interpreta como HTML. */
function escapar(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}


/* ------------------------------------------------------------------------
   ABRIR
   ------------------------------------------------------------------------ */
$(document).on("click", "#btnnuevo", function () {
    cargarCombos(function () {
        limpiarError();
        $("#usuario_form")[0].reset();
        $("#codusu").val('');                  /* vacio = alta */
        $(".rol-check").prop("checked", false);
        $("#activo").prop("checked", true);
        $("#matricula").prop("disabled", true);
        $("#contrasena").prop("required", true);
        $("#ayuda_contrasena").text("Al menos 8 caracteres.");
        $("#btnbaja").addClass("d-none").removeData("id");
    $("#btncontrasena").addClass("d-none");
        $("#lbltitulo").text("Nuevo usuario");
        $("#modalusuario").modal("show");
    });
});

function editar(codusu) {
    cargarCombos(function () {
        $.getJSON(URL_USUARIOS + "?op=buscar", { codusu: codusu })
            .done(function (data) {
                if (!data || data.error) {
                    alertaError((data && data.error) || "No se pudo abrir el usuario.");
                    return;
                }

                limpiarError();
                $("#usuario_form")[0].reset();

                /* El codigo se setea ACA, cuando ya llego la respuesta. La
                   version anterior lo ponia en 0 despues del $.post, o sea
                   antes de que la respuesta llegara, y cada edicion terminaba
                   creando un usuario nuevo. */
                $("#codusu").val(data.codusu);
                $("#nomusu").val(data.nomusu);
                $("#codemp").val(data.codemp || '');
                $("#activo").prop("checked", String(data.activo) === '1');

                var esVet = String(data.es_veterinario) === '1';
                $("#es_veterinario").prop("checked", esVet);
                $("#matricula").val(data.matricula || '').prop("disabled", !esVet);

                $(".rol-check").prop("checked", false);
                $.each(data.roles_elegidos || [], function (i, cod) {
                    $("#rol_" + cod).prop("checked", true);
                });

                /* En edicion la contrasena es opcional: vacia significa
                   "dejala como esta". Antes era obligatoria y venia
                   precargada con la contrasena real en texto plano. */
                $("#contrasena").val('').prop("required", false);
                $("#contrasena2").val('');
                $("#ayuda_extra").remove();
                $("#ayuda_contrasena").text("Dejala vacía para no cambiarla.");

                $("#btnbaja").removeClass("d-none").data("id", codusu);
                $("#btncontrasena").removeClass("d-none")
                                   .data("id", codusu)
                                   .data("nombre", data.nomusu);
                $("#lbltitulo").text("Editar usuario");
                $("#modalusuario").modal("show");
            })
            .fail(function (xhr) {
                alertaError(errorDe(xhr, "No se pudo abrir el usuario."));
            });
    });
}


/* ------------------------------------------------------------------------
   GUARDAR
   ------------------------------------------------------------------------ */
function guardar(e) {
    e.preventDefault();
    limpiarError();

    var pass  = $("#contrasena").val();
    var pass2 = $("#contrasena2").val();

    if (pass !== pass2) {
        mostrarError("Las dos contraseñas no coinciden.");
        return;
    }

    if ($(".rol-check:checked").length === 0) {
        mostrarError("Elegí al menos un rol: un usuario sin rol no puede entrar al sistema.");
        return;
    }

    var boton = $("#btnguardar");
    boton.prop("disabled", true);

    $.ajax({
        url: URL_USUARIOS + "?op=guardar",
        type: "POST",
        dataType: "json",
        data: new FormData($("#usuario_form")[0]),
        contentType: false,
        processData: false
    })
    .done(function (r) {
        /* Se mira el "success" en vez de dar por hecho que salio bien. */
        if (!r || !r.success) {
            mostrarError((r && r.error) || "No se pudo guardar el usuario.");
            return;
        }
        $("#modalusuario").modal("hide");
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        swal.fire({
            title: 'Usuarios',
            text: r.era_alta ? 'Usuario creado.' : 'Cambios guardados.',
            icon: 'success'
        });
    })
    .fail(function (xhr) {
        mostrarError(errorDe(xhr, "No se pudo guardar el usuario. No se guardó nada."));
    })
    .always(function () {
        boton.prop("disabled", false);
    });
}


/* ------------------------------------------------------------------------
   DAR DE BAJA

   Recibe solo el codigo del usuario a dar de baja. El que hace la operacion
   sale de la SESION en el servidor: antes viajaba como parametro, y eso
   significaba que cualquiera podia dar de baja en nombre de otro cambiando
   un numero desde el navegador.
   ------------------------------------------------------------------------ */
function eliminar(codusu) {
    swalEnModal({
        title: "Dar de baja",
        text: "El usuario deja de aparecer y no puede entrar más. Su historial se conserva.",
        icon: "warning",
        confirmButtonText: "Dar de baja",
        showCancelButton: true,
        cancelButtonText: "Cancelar"
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: URL_USUARIOS + "?op=eliminar",
            type: "POST",
            dataType: "json",
            data: { codusu: codusu, csrf: $("input[name=csrf]").val() }
        })
        .done(function (r) {
            /* La recarga de la tabla y el mensaje van DENTRO del done: antes
               estaban afuera del $.post, o sea que corrian antes de que el
               servidor contestara. */
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudo dar de baja el usuario.");
                return;
            }
            $("#modalusuario").modal("hide");
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            swal.fire({ title: 'Usuarios', text: 'Usuario dado de baja.', icon: 'success' });
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudo dar de baja el usuario."));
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
/* Cambiarle la contrasena a OTRO. El modal de la contrasena es el compartido
   de vistas/html/cambiar_contrasena.php, que esta en todas las pantallas.

   PRIMERO SE CIERRA EL DE USUARIO Y DESPUES SE ABRE EL OTRO, en vez de abrir
   uno encima del otro: Bootstrap le atrapa el foco al modal de arriba y dos
   modales apilados se pelean por el, ademas de sumar dos fondos oscuros. Se
   espera al evento hidden, que es cuando el primero termino de cerrarse. */
$(document).on("click", "#btncontrasena", function () {
    var cod    = $(this).data("id");
    var nombre = $(this).data("nombre");
    if (cod === undefined || cod === null || cod === '') { return; }

    $("#modalusuario").one("hidden.bs.modal", function () {
        window.abrirCambioContrasena(cod, nombre);
    });
    $("#modalusuario").modal("hide");
});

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
    var modal = document.querySelector('#modalusuario');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return swal.fire(conf);
}


/* =========================================================================
   PERMISOS DE UN USUARIO

   Los del rol mas los que se le den -o se le quiten- a el solo. La regla de
   como se combinan vive en dbo.PuedeEnPantalla, no aca: esta pantalla solo
   muestra el estado y manda el cambio.

   TRES ESTADOS, no dos:

       ROL  "Según el rol"  no hay fila individual: decide el rol.
       SI   "Sí, siempre"   puede, aunque el rol no lo permita.
       NO   "No, nunca"     no puede, aunque el rol sí lo permita.

   Cada clic avanza al siguiente. "No, nunca" y "Según el rol" se pueden ver
   iguales hoy y no son lo mismo: si mañana el rol gana ese permiso, el que
   quedo en "No, nunca" lo sigue sin tener.

   El color no distingue solo: cada boton dice la palabra, y debajo dice de
   donde sale el estado.
   ========================================================================= */

var ACCIONES_PERMISO = ['Ver', 'Guardar', 'Actualizar', 'Eliminar'];

/* El ciclo. Se define una vez para que el orden no se escriba en dos lados. */
function siguienteModo(modo) {
    if (modo === 'ROL') { return 'SI'; }
    if (modo === 'SI')  { return 'NO'; }
    return 'ROL';
}

function modoDe(propio) {
    if (propio === null || propio === undefined || propio === '') { return 'ROL'; }
    return (String(propio) === '1') ? 'SI' : 'NO';
}

function permisoError(texto) {
    $("#permisos_error").removeClass("d-none").text(texto);
}

function limpiarPermisoError() {
    $("#permisos_error").addClass("d-none").text('');
}

/* Un boton de permiso. `vale` es lo que pasa hoy ('SI'/'NO'), `modo` es en
   que punto del ciclo esta. Son distintos: con modo 'ROL' el estado que vale
   lo pone el rol, y es justo lo que hay que mostrar abajo. */
function botonPermiso(codsubmod, accion, vale, modo) {

    var etiqueta, clase, detalle;

    if (modo === 'SI') {
        etiqueta = 'Sí, siempre';
        clase    = 'btn-success';
        detalle  = 'puesto a este usuario';
    } else if (modo === 'NO') {
        etiqueta = 'No, nunca';
        clase    = 'btn-danger';
        detalle  = 'quitado a este usuario';
    } else {
        etiqueta = 'Según el rol';
        clase    = 'btn-outline-secondary';
        detalle  = (vale === 'SI') ? 'el rol se lo da' : 'el rol no se lo da';
    }

    return '<button type="button" class="btn btn-sm btn-permiso ' + clase + ' permiso-toggle"'
         + ' data-codsubmod="' + codsubmod + '"'
         + ' data-accion="' + accion + '"'
         + ' data-modo="' + modo + '">'
         + escapar(etiqueta)
         + '<small>' + escapar(detalle) + '</small>'
         + '</button>';
}

function permiso(codusu) {

    $("#permisos_codusu").val(codusu);
    limpiarPermisoError();
    $("#permisos_cuerpo").empty();
    $("#permisos_cargando").removeClass("d-none").text('Cargando…');
    $("#permisos_subtitulo").text('');
    $("#modalpermisosusuario").modal("show");

    $.getJSON(URL_USUARIOS + "?op=permisos", { codusu: codusu })
        .done(function (r) {
            if (!r || !r.success) {
                $("#permisos_cargando").addClass("d-none");
                permisoError((r && r.error) || "No se pudieron leer los permisos.");
                return;
            }

            if (!r.permisos || r.permisos.length === 0) {
                $("#permisos_cargando").text('No hay ninguna pantalla con menú cargado.');
                return;
            }

            var filas = [];
            $.each(r.permisos, function (i, p) {
                var celdas = '';
                $.each(ACCIONES_PERMISO, function (j, accion) {
                    celdas += '<td>' + botonPermiso(
                        p.codsubmod, accion, p[accion], modoDe(p[accion + '_propio'])) + '</td>';
                });
                filas.push('<tr data-codsubmod="' + p.codsubmod + '">'
                         + '<td>' + escapar(p.Modulo) + '</td>'
                         + '<td>' + escapar(p.Submodulo) + '</td>'
                         + celdas + '</tr>');
            });

            $("#permisos_cuerpo").html(filas.join(''));
            $("#permisos_cargando").addClass("d-none");
        })
        .fail(function (xhr) {
            $("#permisos_cargando").addClass("d-none");
            permisoError(errorDe(xhr, "No se pudieron leer los permisos."));
        });
}

/* Delegado sobre el cuerpo de la tabla: los botones se vuelven a armar en
   cada apertura del modal. */
$(document).on("click", "#permisos_cuerpo .permiso-toggle", function () {

    var boton     = $(this);
    var codusu    = $("#permisos_codusu").val();
    var codsubmod = boton.data("codsubmod");
    var accion    = boton.data("accion");
    var modo      = siguienteModo(String(boton.data("modo")));

    limpiarPermisoError();
    boton.prop("disabled", true);

    $.ajax({
        url: URL_USUARIOS + "?op=cambiar_permiso",
        type: "POST",
        dataType: "json",
        data: {
            codusu:    codusu,
            codsubmod: codsubmod,
            nomper:    accion,
            modo:      modo,
            csrf:      $("#permisos_csrf").val()
        }
    })
    .done(function (r) {
        if (!r || !r.success) {
            permisoError((r && r.error) || "No se pudo cambiar el permiso.");
            return;
        }
        /* Se repinta con lo que contesto el servidor -vale_ahora- y no con lo
           que el navegador supone: el permiso que vale despues del cambio lo
           calcula la base, que es la que conoce los roles. */
        var vale = (String(r.vale_ahora) === '1') ? 'SI' : 'NO';
        boton.replaceWith(botonPermiso(codsubmod, accion, vale, modo));
    })
    .fail(function (xhr) {
        permisoError(errorDe(xhr, "No se pudo cambiar el permiso."));
    })
    .always(function () {
        boton.prop("disabled", false);
    });
});
