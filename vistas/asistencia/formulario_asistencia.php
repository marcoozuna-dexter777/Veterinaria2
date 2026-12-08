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
     TODO ESTA COLGADO DE #modalasis A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema, asi que una regla suelta
     cambiaria los veinte modulos de golpe.
     ========================================================================= -->
<style>
  #modalasis .modal-dialog { max-width: 580px; }
  #modalasis .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  #modalasis .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalasis .as-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalasis .as-icono .material-symbols-outlined { font-size: 20px; }
  #modalasis .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalasis .as-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  #modalasis .modal-body { padding: 1.5rem; }
  #modalasis .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalasis .form-control,
  #modalasis .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalasis textarea.form-control { height: auto; padding: .625rem .875rem; }
  #modalasis .form-control:focus,
  #modalasis .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalasis .as-req { color: #b42318; }

  /* La franja del horario que le tocaba ese dia. Gris y chica: es contexto,
     no un campo que se edita. */
  #modalasis .as-horario { background: #f9fafb; border: 1px solid #eaecf0;
      border-radius: 8px; padding: .625rem .875rem; font-size: .8125rem;
      color: #475467; margin-top: 1rem; }
  #modalasis .as-horario b { color: #101828; }
  #modalasis .as-tarde { color: #b54708; }

  #modalasis .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalasis .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalasis .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalasis .as-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<div id="modalasis" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="as-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">timer</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="as-ruta">Recursos Humanos · Asistencia</p>
                </div>
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="as_form">

                <input type="hidden" name="csrf" value="<?php echo htmlspecialchars($_SESSION["csrf"], ENT_QUOTES, 'UTF-8'); ?>">

                <!-- El codigo va FUERA de cualquier grilla de campos: un input
                     escondido que sea hijo directo de un contenedor con
                     display:grid igual ocupa una celda y deja un hueco. -->
                <input type="hidden" id="codigo_asistencia" name="codigo_asistencia" value=""/>

                <div class="modal-body">

                    <div class="row gy-3">

                        <div class="col-12">
                            <label class="form-label" for="codemp">
                                Empleado <span class="as-req">*</span>
                            </label>
                            <!-- Lo llena funciones_asistencia.js con op=combos. -->
                            <select class="form-select" id="codemp" name="codemp" required>
                                <option value="">Seleccione un empleado</option>
                            </select>
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="fecha">
                                Fecha <span class="as-req">*</span>
                            </label>
                            <!-- max = hoy: el navegador no deja elegir un dia
                                 que todavia no llego, y el procedimiento lo
                                 rechaza igual por si alguien lo manda a mano.
                                 Lo pone el JS, porque "hoy" cambia. -->
                            <input type="date" class="form-control" id="fecha" name="fecha" required>
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="hora_entrada">Entrada</label>
                            <input type="time" class="form-control" id="hora_entrada" name="hora_entrada">
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="hora_salida">Salida</label>
                            <!-- Vacio es un estado valido y no un olvido:
                                 quiere decir que la persona entro y todavia no
                                 salio. Por eso no es required. -->
                            <input type="time" class="form-control" id="hora_salida" name="hora_salida">
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="observacion">Observación</label>
                            <textarea class="form-control" id="observacion" name="observacion"
                                      rows="2" maxlength="255"
                                      placeholder="Llegó tarde por el tránsito, salió antes por turno médico…"></textarea>
                        </div>

                    </div>

                    <!-- Lo llena el JS con el horario que le tocaba ese dia,
                         para que nadie tenga que calcular a ojo si llego
                         tarde. Si el empleado no tiene horario cargado, no se
                         muestra nada. -->
                    <div class="as-horario" id="as_horario" style="display:none"></div>

                </div>

                <div class="modal-footer">
                    <!-- type="button" y no submit: adentro de un <form>, un
                         boton sin type es submit, y borraria la marcacion al
                         apretar Enter en cualquier campo. -->
                    <button type="button" id="btneliminar" class="btn btn-outline-danger" style="display:none">Borrar</button>
                    <p class="as-obligatorio"><span class="as-req">*</span> obligatorio</p>
                    <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
                    <button type="submit" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div>
    </div>
</div>
