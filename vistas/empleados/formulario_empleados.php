<?php
/* =========================================================================
   FORMULARIO DE EMPLEADOS

   Los combos de cargo y ciudad NO se llenan desde aca con sqlsrv suelto en
   medio del HTML, que es como estaban armados los formularios viejos: eso
   abria una conexion a SQL Server por combo -el formulario de productos
   abria seis- y ademas dejaba la consulta pegada al HTML. Los trae el JS de
   un solo pedido al controlador (op=combos), una vez por sesion.

   El codigo del empleado va en un hidden: vacio = alta, con valor = edicion.
   No hay ningun campo oculto con el usuario de la sesion, a proposito: el
   controlador lo toma de $_SESSION. Mandarlo en el formulario significaba
   que cualquiera podia cambiarlo desde el navegador y guardar en nombre de
   otro.
   ========================================================================= */

/* Token anti-CSRF, compartido con los otros modulos. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<div id="modalempleado" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true">
    <div class="modal-dialog modal-lg">
        <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo">Empleado</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="empleado_form" autocomplete="off">
                <div class="modal-body">

                    <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <!-- Vacio = alta. Con valor = edicion. -->
                    <input type="hidden" id="codemp" name="codemp" value=""/>

                    <!-- Donde aparecen los errores que devuelve el servidor.
                         Va arriba del todo y con role="alert" para que un
                         lector de pantalla lo anuncie al aparecer. -->
                    <div id="empleado_error" class="alert alert-danger d-none" role="alert"></div>

                    <!-- Aviso de que el empleado esta dado de baja. -->
                    <div id="empleado_baja" class="alert alert-warning d-none" role="status"></div>

                    <!-- DOS SOLAPAS.

                         El legajo son siete campos mas, y todos juntos en una
                         sola columna hacian un modal con scroll donde lo de
                         todos los dias -nombre, cargo, telefono- quedaba
                         mezclado con lo que se carga una vez en la vida.

                         Nombre y Apellido son required y viven en la solapa
                         VISIBLE a proposito: un campo required adentro de un
                         panel escondido hace que el navegador cancele el
                         submit con "An invalid form control is not focusable"
                         y no muestre ningun cartel, asi que el boton Guardar
                         parece que no anda. En Legajo no hay ninguno
                         obligatorio.

                         Son pestanas de Bootstrap: no necesitan JS propio. -->
                    <ul class="nav nav-tabs nav-tabs-custom mb-3" role="tablist">
                        <li class="nav-item">
                            <a class="nav-link active" id="tab_datos_link" data-bs-toggle="tab"
                               href="#tab_datos" role="tab">Datos personales</a>
                        </li>
                        <li class="nav-item">
                            <a class="nav-link" data-bs-toggle="tab" href="#tab_legajo" role="tab">
                                Legajo
                            </a>
                        </li>
                    </ul>

                    <div class="tab-content">
                    <div class="tab-pane active" id="tab_datos" role="tabpanel">

                    <div class="row gy-3">

                        <div class="col-md-6">
                            <label for="nomemp" class="form-label">Nombre</label>
                            <input type="text" class="form-control" id="nomemp" name="nomemp"
                                   maxlength="100" required/>
                        </div>

                        <div class="col-md-6">
                            <label for="apeemp" class="form-label">Apellido</label>
                            <input type="text" class="form-control" id="apeemp" name="apeemp"
                                   maxlength="100" required/>
                        </div>

                        <div class="col-md-6">
                            <label for="cedulaemp" class="form-label">Cédula</label>
                            <input type="text" class="form-control" id="cedulaemp" name="cedulaemp"
                                   inputmode="numeric" maxlength="9"/>
                            <div class="form-text">
                                Solo números, sin puntos ni guiones. Se puede dejar vacía.
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="telemp" class="form-label">Teléfono</label>
                            <input type="text" class="form-control" id="telemp" name="telemp"
                                   maxlength="20"/>
                        </div>

                        <div class="col-md-6">
                            <label for="codcar" class="form-label">Cargo</label>
                            <select class="form-select" id="codcar" name="codcar">
                                <option value="">— sin cargo —</option>
                            </select>
                        </div>

                        <div class="col-md-6">
                            <label for="codciu" class="form-label">Ciudad</label>
                            <select class="form-select" id="codciu" name="codciu">
                                <option value="">— sin ciudad —</option>
                            </select>
                        </div>

                        <div class="col-12">
                            <div class="form-check form-switch">
                                <input class="form-check-input" type="checkbox" id="activo" name="activo"
                                       value="1" checked/>
                                <label class="form-check-label" for="activo">Trabaja acá</label>
                            </div>
                            <div class="form-text">
                                Destildado queda como inactivo: sigue en la lista y en el historial,
                                pero se ve que ya no trabaja acá.
                            </div>
                        </div>

                        <!-- Cuantos usuarios del sistema dependen de este
                             empleado. Se muestra porque es la razon por la
                             que la baja puede ser rechazada, y es mejor
                             decirlo antes que dejar que falle. -->
                        <div class="col-12">
                            <div class="text-muted small" id="empleado_usuarios"></div>
                        </div>

                    </div>
                    </div><!-- /tab_datos -->


                    <!-- =====================================================
                         SOLAPA LEGAJO

                         Las siete columnas que conexion/rrhh.sql le agrego a
                         dbo.Empleados. Existian en la base desde el
                         2026-12-07 pero no habia por donde cargarlas: el
                         procedimiento de guardar no las conocia y este
                         formulario no las tenia. Por eso la pantalla de
                         Licencias decia "no se puede calcular" para todos.

                         Ninguno es obligatorio. El unico que desbloquea algo
                         es la fecha de ingreso: de ella salen la antiguedad y
                         los dias de vacaciones que le corresponden.
                         ===================================================== -->
                    <div class="tab-pane" id="tab_legajo" role="tabpanel">
                    <div class="row gy-3">

                        <div class="col-md-6">
                            <label for="fecha_ingreso" class="form-label">Fecha de ingreso</label>
                            <input type="date" class="form-control" id="fecha_ingreso"
                                   name="fecha_ingreso"/>
                            <div class="form-text">
                                De acá salen la antigüedad y los días de vacaciones.
                                Sin esta fecha no se pueden calcular.
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="fecha_egreso" class="form-label">Fecha de salida</label>
                            <input type="date" class="form-control" id="fecha_egreso"
                                   name="fecha_egreso"/>
                            <div class="form-text">
                                Solo si ya no trabaja acá. Al cargarla se destilda
                                «Trabaja acá» en la otra solapa.
                            </div>
                        </div>

                        <!-- Lo que sale de la fecha de ingreso. No se escribe:
                             lo calcula el procedimiento y lo muestra el JS al
                             abrir el empleado. Esta aca, al lado de la fecha
                             que lo produce, para que se vea para que sirve
                             cargarla. -->
                        <div class="col-12">
                            <div class="alert alert-light border mb-0 py-2 px-3" id="legajo_calculado">
                                <span class="text-muted small">
                                    Antigüedad y vacaciones: se calculan al cargar la fecha de ingreso.
                                </span>
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="tipo_contrato" class="form-label">Tipo de contrato</label>
                            <!-- Esta lista esta IGUAL en dbo.EsTipoContratoValido.
                                 Duplicada a proposito: esto es comodidad, la
                                 funcion es la regla. Si se agrega uno, va en los
                                 dos lados. -->
                            <select class="form-select" id="tipo_contrato" name="tipo_contrato">
                                <option value="">— sin especificar —</option>
                                <option value="Indefinido">Indefinido</option>
                                <option value="Plazo determinado">Plazo determinado</option>
                                <option value="Periodo de prueba">Período de prueba</option>
                                <option value="Aprendizaje">Aprendizaje</option>
                                <option value="Pasantia">Pasantía</option>
                                <option value="Honorarios">Honorarios</option>
                            </select>
                        </div>

                        <div class="col-md-6">
                            <label for="matricula_profesional" class="form-label">
                                Matrícula profesional
                            </label>
                            <input type="text" class="form-control" id="matricula_profesional"
                                   name="matricula_profesional" maxlength="30"/>
                            <div class="form-text">
                                Para los veterinarios. No puede repetirse entre empleados activos.
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="email" class="form-label">Correo electrónico</label>
                            <input type="email" class="form-control" id="email" name="email"
                                   maxlength="120"/>
                        </div>

                        <div class="col-12"><hr class="my-1"/></div>

                        <div class="col-12">
                            <div class="fw-semibold small text-muted">
                                A quién avisar en una emergencia
                            </div>
                        </div>

                        <div class="col-md-6">
                            <label for="emergencia_nombre" class="form-label">Nombre</label>
                            <input type="text" class="form-control" id="emergencia_nombre"
                                   name="emergencia_nombre" maxlength="100"/>
                        </div>

                        <div class="col-md-6">
                            <label for="emergencia_telefono" class="form-label">Teléfono</label>
                            <input type="text" class="form-control" id="emergencia_telefono"
                                   name="emergencia_telefono" maxlength="30"/>
                        </div>

                    </div>
                    </div><!-- /tab_legajo -->
                    </div><!-- /tab-content -->
                </div>

                <!-- El pie tiene la baja a la IZQUIERDA, separada de Guardar por
                     todo el ancho del modal: son acciones de distinto peso y una
                     al lado de la otra invita al clic equivocado.
                     type="button" a proposito: adentro de un <form>, un boton sin
                     type es submit y daria de baja al apretar Enter en cualquier
                     campo.

                     Arrancan escondidos. El JS muestra Dar de baja en una edicion
                     y Reactivar solo si el empleado ya esta dado de baja. -->
                <div class="modal-footer justify-content-between">
                    <div>
                        <button type="button" class="btn btn-outline-danger d-none" id="btnbaja">
                            Dar de baja este empleado
                        </button>
                        <button type="button" class="btn btn-outline-success d-none" id="btnreactivar">
                            Reactivar este empleado
                        </button>
                    </div>
                    <div>
                        <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                        <button type="submit" class="btn btn-primary" id="btnguardar">Guardar</button>
                    </div>
                </div>
            </form>

        </div>
    </div>
</div>
