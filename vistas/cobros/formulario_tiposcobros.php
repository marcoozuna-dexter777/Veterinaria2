<?php
/* =========================================================================
   FORMULARIO DE TIPOS DE COBRO

   ESTE FORMULARIO NO EXISTIA. La pantalla tenia la grilla y el boton "Nuevo
   Registro", pero no habia ningun modal que abrir: el boton no hacia nada.
   Y el controlador, del otro lado, guardaba ciudades.
   ========================================================================= */

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<div id="modaltipo" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true">
    <div class="modal-dialog">
        <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo">Tipo de cobro</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="tipo_form" autocomplete="off">
                <div class="modal-body">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
                    <input type="hidden" id="codigo_tipo_cobro" name="codigo_tipo_cobro" value=""/>

                    <div id="tipo_error" class="alert alert-danger d-none" role="alert"></div>

                    <div class="row gy-3">

                        <div class="col-12">
                            <label for="nombre" class="form-label">Nombre</label>
                            <input type="text" class="form-control" id="nombre" name="nombre"
                                   maxlength="50" required/>
                            <div class="form-text">
                                Como aparece al cobrar una venta: efectivo, transferencia, tarjeta.
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="codesta" class="form-label">Estado</label>
                            <select class="form-select" id="codesta" name="codesta" required>
                                <option value="">Seleccioná un estado</option>
                            </select>
                            <div class="form-text">
                                Inactivo lo deja fuera de la lista de la caja, sin borrarlo.
                            </div>
                        </div>

                        <div class="col-12">
                            <p class="text-muted mb-0" id="tipo_en_uso"></p>
                        </div>

                    </div>
                </div>

                <!-- El pie tiene la baja a la IZQUIERDA, separada de Guardar por
                     todo el ancho del modal: son acciones de distinto peso y
                     una esta al lado de la otra invita al clic equivocado.
                     type="button" a proposito: adentro de un <form>, un boton
                     sin type es submit y daria de baja al apretar Enter en
                     cualquier campo.

                     Arranca escondido. El JS lo muestra solo en una edicion:
                     en un alta no hay nada que dar de baja. -->
                <div class="modal-footer justify-content-between">
                    <button type="button" class="btn btn-outline-danger d-none" id="btnbaja">
                        Dar de baja este tipo de cobro
                    </button>
                    <div>
                        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                        <button type="submit" class="btn btn-primary" id="btnguardar">Guardar</button>
                    </div>
                </div>
            </form>

        </div>
    </div>
</div>
