<?php
/* =========================================================================
   Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar, y una pagina de otro sitio no puede leerlo. El
   controlador rechaza guardar y eliminar sin el.
   ========================================================================= */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- =========================================================================
     TODO ESTA COLGADO DE #modalhorario A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema, asi que una regla suelta
     cambiaria los veinte modulos de golpe.
     ========================================================================= -->
<style>
  #modalhorario .modal-dialog { max-width: 560px; }
  #modalhorario .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  #modalhorario .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalhorario .ho-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalhorario .ho-icono .material-symbols-outlined { font-size: 20px; }
  #modalhorario .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalhorario .ho-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  #modalhorario .modal-body { padding: 1.5rem; }
  #modalhorario .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalhorario .form-control,
  #modalhorario .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalhorario .form-control:focus,
  #modalhorario .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalhorario .ho-req { color: #b42318; }
  #modalhorario .ho-aviso { font-size: .8125rem; color: #667085; margin: .75rem 0 0; }

  #modalhorario .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalhorario .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalhorario .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalhorario .ho-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalhorario" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="ho-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">schedule</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="ho-ruta">Recursos Humanos · Horarios de trabajo</p>
                </div>
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="ho_form">

                <input type="hidden" name="csrf" value="<?php echo htmlspecialchars($_SESSION["csrf"], ENT_QUOTES, 'UTF-8'); ?>">

                <!-- El codigo va FUERA de cualquier grilla de campos: un input
                     escondido que sea hijo directo de un contenedor con
                     display:grid igual ocupa una celda y deja un hueco. -->
                <input type="hidden" id="codigo_horario" name="codigo_horario" value=""/>

                <div class="modal-body">

                    <div class="row gy-3">

                        <div class="col-12">
                            <label class="form-label" for="codemp">
                                Empleado <span class="ho-req">*</span>
                            </label>
                            <!-- Lo llena funciones_horarios.js con op=combos. -->
                            <select class="form-select" id="codemp" name="codemp" required>
                                <option value="">Seleccione un empleado</option>
                            </select>
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="dia_semana">
                                Día <span class="ho-req">*</span>
                            </label>
                            <!-- Los value son la numeracion con la que se
                                 guarda dia_semana: 1 = domingo ... 7 = sabado.
                                 El lunes va primero en la lista porque es como
                                 se piensa una semana de trabajo, pero su
                                 numero sigue siendo el 2. -->
                            <select class="form-select" id="dia_semana" name="dia_semana" required>
                                <option value="">Seleccione un día</option>
                                <option value="2">Lunes</option>
                                <option value="3">Martes</option>
                                <option value="4">Miércoles</option>
                                <option value="5">Jueves</option>
                                <option value="6">Viernes</option>
                                <option value="7">Sábado</option>
                                <option value="1">Domingo</option>
                            </select>
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="hora_desde">
                                Entra <span class="ho-req">*</span>
                            </label>
                            <input type="time" class="form-control" id="hora_desde" name="hora_desde" required>
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="hora_hasta">
                                Sale <span class="ho-req">*</span>
                            </label>
                            <input type="time" class="form-control" id="hora_hasta" name="hora_hasta" required>
                        </div>

                    </div>

                    <!-- No es un error: una guardia que entra 22:00 y sale
                         06:00 es un turno que cruza la medianoche, y el
                         sistema lo cuenta bien. Se avisa para que nadie crea
                         que se equivoco al cargarlo. -->
                    <p class="ho-aviso" id="ho_cruza" style="display:none">
                        Este turno cruza la medianoche. Se cuenta como las horas que van
                        de la entrada a la salida del día siguiente.
                    </p>

                </div>

                <div class="modal-footer">
                    <!-- type="button" y no submit: adentro de un <form>, un
                         boton sin type es submit, y borraria el horario al
                         apretar Enter en cualquier campo. -->
                    <button type="button" id="btneliminar" class="btn btn-outline-danger" style="display:none">Borrar</button>
                    <p class="ho-obligatorio"><span class="ho-req">*</span> obligatorio</p>
                    <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
                    <button type="submit" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div>
    </div>
</div>
