/* ===========================================================================
   CAMBIAR LA CONTRASEÑA

   Atiende el modal de vistas/html/cambiar_contrasena.php, que esta en las 49
   pantallas porque lo incluye header.php.

   DOS FORMAS DE ABRIRLO:

     1. El item "Cambiar mi contraseña" del menu del usuario (arriba a la
        derecha). No hace falta javascript de la pantalla: el clic va
        delegado desde aca.

     2. window.abrirCambioContrasena(codusu, nombre) desde otra pantalla.
        Lo usa Usuarios para que un administrador le cambie la clave a
        alguien que se la olvido.

   LO QUE ACA NO SE DECIDE: si la contrasena actual es correcta, si la nueva
   es aceptable y si quien pide el cambio tiene derecho. Todo eso lo resuelve
   el servidor. Las comprobaciones de este archivo son para avisar rapido y
   no mandar un pedido que ya se sabe que va a fallar; sacarlas desde el
   navegador no saltea nada.

   EL CLIC VA DELEGADO SOBRE document y no sobre el boton: el menu del
   usuario se arma con el HTML de la pagina, pero el modal puede abrirse
   desde una pantalla que recarga partes de si misma, y un handler puesto
   sobre el elemento se pierde en la primera recarga.
   =========================================================================== */
(function ($) {
    "use strict";

    var URL = "../../controladores/usuario.php";

    /* --------------------------------------------------------------------
       Avisos. Van DENTRO del modal, no en un SweetAlert colgado del body:
       Bootstrap le atrapa el foco a todo lo que queda fuera del modal
       abierto, asi que un cartel de afuera se ve pero no se le puede dar
       con el teclado. Es la misma razon por la que funcciones_usuario.js
       tiene swalEnModal.
       -------------------------------------------------------------------- */
    function mostrarError(texto) {
        $('#pwd_error').text(texto).removeClass('d-none');
    }

    function limpiarError() {
        $('#pwd_error').addClass('d-none').text('');
    }

    function errorDe(xhr, porDefecto) {
        var r = xhr.responseText;
        if (typeof r === 'string') {
            try { r = JSON.parse(r); } catch (e) { r = null; }
        }
        if (r && r.error) { return r.error; }
        if (xhr.status === 401) { return "Tu sesión expiró. Volvé a entrar."; }
        return porDefecto;
    }

    /* --------------------------------------------------------------------
       ABRIR

       Sin argumentos abre la propia. Con un codusu distinto al de la sesion
       abre la de esa persona y esconde el campo de la contrasena actual,
       que el administrador no tiene por que saber.
       -------------------------------------------------------------------- */
    window.abrirCambioContrasena = function (codusu, nombre) {
        var yo    = parseInt($('#pwd_yo').val(), 10);
        var quien = (codusu === undefined || codusu === null || codusu === '')
                    ? yo : parseInt(codusu, 10);
        var propia = (quien === yo);

        limpiarError();
        $('#contrasena_form')[0].reset();
        $('#pwd_codusu').val(quien);

        if (propia) {
            $('#lblcontrasena').text('Cambiar mi contraseña');
            $('#pwd_bloque_actual').removeClass('d-none');
            $('#pwd_ajeno').addClass('d-none').text('');
        } else {
            $('#lblcontrasena').text('Cambiar la contraseña de otro usuario');
            $('#pwd_bloque_actual').addClass('d-none');
            $('#pwd_ajeno')
                .text('Le estás cambiando la contraseña a ' + (nombre || ('el usuario ' + quien))
                      + '. La va a necesitar la próxima vez que entre: avisale cuál quedó.')
                .removeClass('d-none');
        }

        $('#modalcontrasena').modal('show');
    };

    /* El item del menu del usuario. */
    $(document).on('click', '#abrir_cambio_contrasena', function (e) {
        e.preventDefault();
        window.abrirCambioContrasena();
    });

    /* Al abrirse, el foco va al primer campo que se usa. */
    $(document).on('shown.bs.modal', '#modalcontrasena', function () {
        var actualVisible = !$('#pwd_bloque_actual').hasClass('d-none');
        $(actualVisible ? '#pwd_actual' : '#pwd_nueva').trigger('focus');
    });

    /* --------------------------------------------------------------------
       GUARDAR
       -------------------------------------------------------------------- */
    $(document).on('submit', '#contrasena_form', function (e) {
        e.preventDefault();
        limpiarError();

        var yo     = parseInt($('#pwd_yo').val(), 10);
        var quien  = parseInt($('#pwd_codusu').val(), 10);
        var propia = (quien === yo);

        var actual = $('#pwd_actual').val();
        var nueva  = $('#pwd_nueva').val();
        var nueva2 = $('#pwd_nueva2').val();

        if (propia && $.trim(actual) === '') {
            mostrarError('Escribí tu contraseña actual.');
            $('#pwd_actual').trigger('focus');
            return;
        }
        if (nueva.length < 8) {
            mostrarError('La contraseña nueva tiene que tener al menos 8 caracteres.');
            $('#pwd_nueva').trigger('focus');
            return;
        }
        if (nueva !== nueva2) {
            mostrarError('Las dos contraseñas nuevas no son iguales.');
            $('#pwd_nueva2').trigger('focus');
            return;
        }
        if (propia && nueva === actual) {
            mostrarError('La contraseña nueva es igual a la actual.');
            $('#pwd_nueva').trigger('focus');
            return;
        }

        /* Se bloquea el boton mientras viaja el pedido: dos clics seguidos
           mandan dos cambios, y el segundo llega con la "actual" ya vieja. */
        var boton = $('#pwd_guardar');
        boton.prop('disabled', true).text('Guardando...');

        var datos = {
            codusu: quien,
            nueva:  nueva,
            csrf:   $('#pwd_csrf').val()
        };
        if (propia) { datos.actual = actual; }

        $.ajax({
            url: URL + "?op=cambiar_contrasena",
            type: "POST",
            dataType: "json",
            data: datos
        })
        .done(function (r) {
            if (!r || !r.success) {
                mostrarError((r && r.error) || 'No se pudo cambiar la contraseña.');
                return;
            }
            $('#contrasena_form')[0].reset();
            $('#modalcontrasena').modal('hide');
            swal.fire({
                title: 'Contraseña',
                text: propia
                      ? 'Tu contraseña quedó cambiada. La próxima vez que entres usá la nueva.'
                      : 'La contraseña quedó cambiada.',
                icon: 'success'
            });
        })
        .fail(function (xhr) {
            mostrarError(errorDe(xhr, 'No se pudo cambiar la contraseña.'));
        })
        .always(function () {
            boton.prop('disabled', false).text('Guardar');
        });
    });

    /* Al cerrar se vacian los campos: si no, las contrasenas quedan escritas
       en la pagina hasta que alguien recargue. */
    $(document).on('hidden.bs.modal', '#modalcontrasena', function () {
        $('#contrasena_form')[0].reset();
        limpiarError();
    });

})(jQuery);
