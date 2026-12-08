<?php
/* =========================================================================
   Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar, y una pagina de otro sitio no puede leerlo. El
   controlador rechaza guardar, responder y anular sin el.
   ========================================================================= */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- =========================================================================
     TODO ESTA COLGADO DE #modallic A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema, asi que una regla suelta
     cambiaria los veinte modulos de golpe.
     ========================================================================= -->
<style>
  #modallic .modal-dialog { max-width: 600px; }
  #modallic .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  #modallic .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modallic .li-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modallic .li-icono .material-symbols-outlined { font-size: 20px; }
  #modallic .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modallic .li-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  #modallic .modal-body { padding: 1.5rem; }
  #modallic .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modallic .form-control,
  #modallic .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modallic textarea.form-control { height: auto; padding: .625rem .875rem; }
  #modallic .form-control:focus,
  #modallic .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modallic .form-control:disabled,
  #modallic .form-select:disabled { background-color: #f2f4f7; color: #667085; }
  #modallic .li-req { color: #b42318; }

  /* El estado, arriba de todo: es lo primero que alguien quiere saber al
     abrir una licencia. */
  #modallic .li-estado { display: inline-flex; align-items: center; gap: .4rem;
      font-size: .75rem; font-weight: 600; padding: .25rem .625rem;
      border-radius: 20px; text-transform: uppercase; letter-spacing: .04em; }
  #modallic .li-estado.solicitada { background: #fef0c7; color: #b54708; }
  #modallic .li-estado.aprobada   { background: #d1fadf; color: #027a48; }
  #modallic .li-estado.rechazada  { background: #fee4e2; color: #b42318; }
  #modallic .li-estado.anulada    { background: #f2f4f7; color: #667085; }

  /* El saldo de vacaciones del ano. Gris: es contexto, no un campo. */
  #modallic .li-saldo { background: #f9fafb; border: 1px solid #eaecf0;
      border-radius: 8px; padding: .625rem .875rem; font-size: .8125rem;
      color: #475467; margin-top: 1rem; }
  #modallic .li-saldo b { color: #101828; }
  #modallic .li-pasado { color: #b42318; }

  #modallic .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modallic .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modallic .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modallic .li-espacio { flex: 1 1 auto; }
</style>

<div id="modallic" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="li-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">event_available</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <h5 class="modal-title" id="lbltitulo"></h5>
                    <p class="li-ruta">Recursos Humanos · Vacaciones y permisos</p>
                </div>
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="li_form">

                <input type="hidden" name="csrf" value="<?php echo htmlspecialchars($_SESSION["csrf"], ENT_QUOTES, 'UTF-8'); ?>">

                <!-- El codigo va FUERA de cualquier grilla de campos: un input
                     escondido que sea hijo directo de un contenedor con
                     display:grid igual ocupa una celda y deja un hueco. -->
                <input type="hidden" id="codigo_licencia" name="codigo_licencia" value=""/>

                <div class="modal-body">

                    <!-- Lo llena el JS. En un alta no hay estado todavia. -->
                    <div id="li_estado_caja" style="display:none; margin-bottom:1rem">
                        <span class="li-estado" id="li_estado"></span>
                        <span id="li_respondio" style="font-size:.8125rem; color:#667085; margin-left:.5rem"></span>
                    </div>

                    <div class="row gy-3">

                        <div class="col-12">
                            <label class="form-label" for="codemp">
                                Empleado <span class="li-req">*</span>
                            </label>
                            <!-- Lo llena funciones_licencias.js con op=combos. -->
                            <select class="form-select" id="codemp" name="codemp" required>
                                <option value="">Seleccione un empleado</option>
                            </select>
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="tipo">
                                Tipo <span class="li-req">*</span>
                            </label>
                            <select class="form-select" id="tipo" name="tipo" required>
                                <option value="">Seleccione un tipo</option>
                            </select>
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="fecha_desde">
                                Desde <span class="li-req">*</span>
                            </label>
                            <input type="date" class="form-control" id="fecha_desde" name="fecha_desde" required>
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="fecha_hasta">
                                Hasta <span class="li-req">*</span>
                            </label>
                            <input type="date" class="form-control" id="fecha_hasta" name="fecha_hasta" required>
                        </div>

                        <div class="col-6">
                            <label class="form-label" for="dias_habiles">Días hábiles</label>
                            <!-- Se calcula solo contando de lunes a viernes,
                                 pero QUEDA EDITABLE: el sistema no tiene tabla
                                 de feriados, asi que lo que calcula es el tope
                                 y quien carga sabe si cayo un feriado en el
                                 medio. -->
                            <input type="number" class="form-control" id="dias_habiles" name="dias_habiles"
                                   min="0" step="1" placeholder="se calcula solo">
                        </div>

                        <div class="col-12">
                            <label class="form-label" for="motivo">Motivo</label>
                            <textarea class="form-control" id="motivo" name="motivo"
                                      rows="2" maxlength="255"></textarea>
                        </div>

                    </div>

                    <!-- El saldo de vacaciones del ano de la licencia. Lo
                         llena el JS y solo aparece cuando el tipo es
                         VACACIONES: en un permiso por duelo el saldo no viene
                         al caso. -->
                    <div class="li-saldo" id="li_saldo" style="display:none"></div>

                </div>

                <div class="modal-footer">
                    <!-- type="button" en los tres: adentro de un <form>, un
                         boton sin type es submit, y aprobaria la licencia al
                         apretar Enter en cualquier campo. -->
                    <button type="button" id="btneliminar" class="btn btn-outline-danger" style="display:none">Anular</button>
                    <span class="li-espacio"></span>
                    <button type="button" id="btnrechazar" class="btn btn-outline-danger" style="display:none">Rechazar</button>
                    <button type="button" id="btnaprobar" class="btn btn-success" style="display:none">Aprobar</button>
                    <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
                    <button type="submit" id="btnguardar" class="btn btn-primary">Guardar</button>
                </div>

            </form>

        </div>
    </div>
</div>
