<?php
/* =========================================================================
   MODAL PARA CAMBIAR LA PROPIA FOTO

   Va al lado del de cambiar contrasena y por los mismos motivos: lo incluye
   header.php, asi que lo tienen las 51 pantallas sin tocar ninguna, y va
   FUERA de <header> porque adentro de la barra -que esta posicionada-
   Bootstrap lo recorta.

   NO hay ningun campo con el codigo de usuario, ni oculto ni visible. El
   controlador usa el de la sesion. Si hubiera un campo, cualquiera podria
   cambiarle la foto a otro escribiendo otro numero.
   ========================================================================= */

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}

/* Se vuelve a pedir aca por si este archivo se incluye desde otro lado.
   imagenes_comunes.php memoriza, asi que no es una consulta mas. */
require_once(__DIR__ . "/imagenes_comunes.php");
$foto_actual = url_foto_usuario();
?>
<div id="modalfoto" class="modal fade" tabindex="-1" aria-labelledby="lblfoto" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lblfoto">Mi foto</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form id="foto_form" autocomplete="off">
                <div class="modal-body">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <div id="foto_error" class="alert alert-danger d-none" role="alert"></div>

                    <div class="text-center mb-3">
                        <!-- La vista previa. Arranca con lo que haya hoy: la
                             foto cargada, o el circulo con las iniciales. El
                             JS la reemplaza apenas se elige un archivo, antes
                             de subir nada, asi se ve como va a quedar. -->
                        <div id="foto_previa" class="d-inline-block">
                            <?php if ($foto_actual !== null) { ?>
                                <img src="<?php echo htmlspecialchars($foto_actual, ENT_QUOTES, 'UTF-8'); ?>"
                                     class="rounded-circle" style="width:120px;height:120px;object-fit:cover"
                                     alt="Mi foto">
                            <?php } else { ?>
                                <span class="rounded-circle d-inline-flex align-items-center justify-content-center text-white fw-semibold"
                                      style="width:120px;height:120px;font-size:2.4rem;background-color: <?php echo color_inicial_usuario(); ?>">
                                    <?php echo htmlspecialchars(iniciales_usuario(), ENT_QUOTES, 'UTF-8'); ?>
                                </span>
                            <?php } ?>
                        </div>
                    </div>

                    <div class="mb-2">
                        <label for="foto_archivo" class="form-label">Elegí una imagen</label>
                        <!-- accept filtra lo que ofrece el explorador de
                             archivos; es comodidad, no seguridad. Quien
                             quiera igual puede mandar otra cosa, y para eso
                             estan las validaciones del servidor. -->
                        <input type="file" class="form-control" id="foto_archivo" name="imagen"
                               accept="image/jpeg,image/png,image/webp"/>
                        <div class="form-text">
                            JPG, PNG o WEBP, hasta 4 MB. Se recorta en un círculo,
                            así que una foto cuadrada queda mejor.
                        </div>
                    </div>

                </div>

                <div class="modal-footer justify-content-between">
                    <div>
                        <!-- Solo tiene sentido si hay algo que quitar. El JS
                             lo esconde cuando el usuario ya esta en iniciales. -->
                        <button type="button" class="btn btn-outline-danger <?php echo $foto_actual === null ? 'd-none' : ''; ?>"
                                id="btnquitarfoto">
                            Quitar mi foto
                        </button>
                    </div>
                    <div>
                        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                        <button type="submit" class="btn btn-primary" id="btnguardarfoto">Guardar</button>
                    </div>
                </div>
            </form>

        </div>
    </div>
</div>
