<?php
/* =========================================================================
   PERMISOS DE UN USUARIO

   Existia un archivo con este nombre en vistas/rol/, con el mismo id de
   modal que el de roles (#modalmodulos) y una tabla de tres columnas. Nunca
   se incluyo en ninguna pantalla y no tenia con que hablar: la tabla
   dbo.PermisosUsuarios estaba vacia y ningun procedimiento la leia.

   Este lo reemplaza y vive en la carpeta de usuarios, que es donde se usa.
   Id propio -#modalpermisosusuario- para no pisar al de roles el dia que las
   dos pantallas compartan algo.

   LOS TRES ESTADOS de cada permiso, que es lo que hay que entender de esta
   pantalla:

       "Segun el rol"   no hay nada cargado para este usuario: decide su rol.
                        Debajo dice que esta dando el rol hoy.
       "Si, siempre"    se lo dimos a el. Puede, aunque el rol no lo permita.
       "No, nunca"      se lo quitamos a el. No puede, aunque el rol si.

   Cada clic avanza al siguiente y vuelve a empezar. "No, nunca" y "Segun el
   rol" pueden verse iguales hoy -si el rol tampoco da el permiso- y no son
   lo mismo: el dia que al rol se le agregue ese permiso, el que quedo en
   "No, nunca" lo sigue sin tener.

   El estado NUNCA se distingue solo por el color: cada boton dice la palabra.
   ========================================================================= */

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
    #modalpermisosusuario .modal-dialog { max-width: 1100px; }
    #modalpermisosusuario .tabla-permisos th,
    #modalpermisosusuario .tabla-permisos td { vertical-align: middle; }
    #modalpermisosusuario .btn-permiso { min-width: 8.5rem; text-align: left; }
    #modalpermisosusuario .btn-permiso small { display: block; font-weight: 400; opacity: .85; }
</style>

<div id="modalpermisosusuario" class="modal fade" tabindex="-1"
     aria-labelledby="permisos_titulo" aria-hidden="true">
    <div class="modal-dialog modal-dialog-scrollable">
        <div class="modal-content">

            <div class="modal-header">
                <div>
                    <h5 class="modal-title" id="permisos_titulo">Permisos</h5>
                    <div class="text-muted small" id="permisos_subtitulo"></div>
                </div>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <div class="modal-body">

                <input type="hidden" id="permisos_codusu" value=""/>
                <input type="hidden" id="permisos_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                <div id="permisos_error" class="alert alert-danger d-none" role="alert"></div>

                <p class="text-muted">
                    Cada permiso arranca en <strong>Según el rol</strong>. Tocándolo pasa a
                    <strong>Sí, siempre</strong>, después a <strong>No, nunca</strong>, y vuelve a
                    empezar. Lo que cargues acá le gana a lo que diga el rol.
                </p>

                <div class="table-responsive">
                    <table class="table table-sm table-bordered table-striped align-middle tabla-permisos">
                        <thead class="table-light">
                            <tr>
                                <th scope="col">Módulo</th>
                                <th scope="col">Pantalla</th>
                                <th scope="col">Ver</th>
                                <th scope="col">Guardar</th>
                                <th scope="col">Actualizar</th>
                                <th scope="col">Eliminar</th>
                            </tr>
                        </thead>
                        <tbody id="permisos_cuerpo">
                        </tbody>
                    </table>
                </div>

                <div id="permisos_cargando" class="text-muted">Cargando…</div>

            </div>

            <div class="modal-footer">
                <div class="text-muted small me-auto">
                    Cada cambio se guarda solo, al tocarlo.
                </div>
                <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
            </div>

        </div>
    </div>
</div>
