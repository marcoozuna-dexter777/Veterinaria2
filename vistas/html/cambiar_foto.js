/* =========================================================================
   CAMBIAR MI FOTO

   Lo carga js.php al final del body, igual que cambiar_contrasena.js, asi
   que cuando esto corre jQuery y el modal ya existen.

   Todo lo que valida este archivo lo vuelve a validar el servidor. Lo de
   aca es para que el usuario se entere al instante en vez de esperar una
   subida de 4 MB para que le digan que no; no es seguridad. La seguridad
   esta en controladores/imagenes.php, que no se fia de nada de esto.
   ========================================================================= */

var URL_IMAGENES = '../../controladores/imagenes.php';

/* Los mismos limites que el servidor, escritos aca para avisar antes. Si
   alguna vez cambian alla, cambian aca: que el navegador deje pasar algo
   que el servidor rechaza es solo una molestia, al reves seria un bug. */
var FOTO_MAX_BYTES = 4 * 1024 * 1024;
var FOTO_TIPOS = ['image/jpeg', 'image/png', 'image/webp'];

function fotoError(texto) {
    $('#foto_error').removeClass('d-none').text(texto);
}

function fotoLimpiarError() {
    $('#foto_error').addClass('d-none').text('');
}

$(document).on('click', '#abrir_cambio_foto', function (e) {
    e.preventDefault();
    fotoLimpiarError();
    $('#foto_archivo').val('');
    $('#modalfoto').modal('show');
});

/* LA VISTA PREVIA, antes de subir nada.

   Se usa URL.createObjectURL y no un FileReader: el FileReader lee el
   archivo entero a memoria en base64 -un tercio mas grande- solo para
   mostrarlo. createObjectURL le da al navegador una referencia al archivo
   que ya tiene. Despues se libera con revokeObjectURL, porque si no el
   archivo se queda en memoria hasta que se recargue la pagina. */
$(document).on('change', '#foto_archivo', function () {
    fotoLimpiarError();

    var archivo = this.files && this.files[0];
    if (!archivo) { return; }

    if (FOTO_TIPOS.indexOf(archivo.type) === -1) {
        fotoError('Solo se aceptan imágenes JPG, PNG o WEBP.');
        $(this).val('');
        return;
    }

    if (archivo.size > FOTO_MAX_BYTES) {
        fotoError('La imagen pesa ' + (archivo.size / 1024 / 1024).toFixed(1)
                + ' MB y el máximo son 4 MB.');
        $(this).val('');
        return;
    }

    var url = URL.createObjectURL(archivo);
    var img = $('<img>', {
        src: url,
        class: 'rounded-circle',
        alt: 'Vista previa'
    }).css({ width: '120px', height: '120px', 'object-fit': 'cover' })
      .on('load', function () { URL.revokeObjectURL(url); });

    $('#foto_previa').empty().append(img);
});

$(document).on('submit', '#foto_form', function (e) {
    e.preventDefault();
    fotoLimpiarError();

    var entrada = document.getElementById('foto_archivo');
    if (!entrada.files || !entrada.files[0]) {
        fotoError('Elegí una imagen primero.');
        return;
    }

    var boton = $('#btnguardarfoto');
    boton.prop('disabled', true).text('Subiendo…');

    $.ajax({
        url: URL_IMAGENES + '?op=subir_foto',
        type: 'POST',
        dataType: 'json',
        data: new FormData(this),
        contentType: false,
        processData: false
    })
    .done(function (r) {
        /* Se mira el success y no se da por hecho que salio bien: en este
           sistema ya nos paso que un cartel verde tapara un guardado que
           nunca ocurrio. */
        if (!r || r.success !== true) {
            fotoError((r && r.error) || 'No se pudo guardar la foto.');
            return;
        }
        /* Recargar en vez de cambiar el <img> a mano: la foto aparece en la
           barra de arriba Y en el modal, y la barra la dibuja PHP. Recargar
           deja las dos al dia con una linea, sin dos caminos que puedan
           quedar distintos. */
        location.reload();
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar la foto.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { }
        fotoError(msg);
    })
    .always(function () {
        boton.prop('disabled', false).text('Guardar');
    });
});

$(document).on('click', '#btnquitarfoto', function () {
    fotoLimpiarError();

    var boton = $(this);
    boton.prop('disabled', true);

    $.ajax({
        url: URL_IMAGENES + '?op=quitar_foto',
        type: 'POST',
        dataType: 'json',
        data: { csrf: $('#foto_form input[name=csrf]').val() }
    })
    .done(function (r) {
        if (!r || r.success !== true) {
            fotoError((r && r.error) || 'No se pudo quitar la foto.');
            boton.prop('disabled', false);
            return;
        }
        location.reload();
    })
    .fail(function (xhr) {
        var msg = 'No se pudo quitar la foto.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { }
        fotoError(msg);
        boton.prop('disabled', false);
    });
});
