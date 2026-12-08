<?php
/* Fragmento: lo incluye vistas/turnos/index.php. Pedido directo por URL no
   tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con
   la ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
?>

<div id="modaltur" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="tur_titulo">Turno</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <input type="hidden" id="codigo_turno" value=""/>
      <div id="tur_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3">

        <div class="col-md-12 position-relative">
          <label class="form-label req" for="tur_masc_buscar">Mascota</label>
          <input type="text" class="form-control" id="tur_masc_buscar"
                 placeholder="Nombre de la mascota, del dueño, documento o teléfono…">
          <div id="tur_masc_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="tur_codmasc" value=""/>
          <input type="hidden" id="tur_codclie" value=""/>
          <div class="pista" id="tur_masc_elegida">—</div>
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="tur_fecha">Día</label>
          <input type="date" class="form-control" id="tur_fecha">
        </div>

        <div class="col-md-3">
          <label class="form-label req" for="tur_hora">Hora</label>
          <input type="time" class="form-control" id="tur_hora" step="300">
        </div>

        <div class="col-md-3">
          <label class="form-label" for="tur_duracion">Dura</label>
          <div class="input-group">
            <input type="number" class="form-control" id="tur_duracion" min="5" max="480" step="5" value="30">
            <span class="input-group-text">min</span>
          </div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="tur_estado">Estado</label>
          <select class="form-select" id="tur_estado">
            <option value="PENDIENTE">Pendiente</option>
            <option value="CONFIRMADO">Confirmado</option>
          </select>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="tur_vet">Veterinario</label>
          <select class="form-select" id="tur_vet"><option value="">—</option></select>
          <div class="pista">Si lo elegís, el sistema avisa si se pisa con otro turno suyo.</div>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="tur_motivo">Motivo</label>
          <input type="text" class="form-control" id="tur_motivo" maxlength="255"
                 placeholder="Control, vacuna, castración…">
        </div>

        <div class="col-md-12">
          <label class="form-label" for="tur_observacion">Observación</label>
          <input type="text" class="form-control" id="tur_observacion" maxlength="255">
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="tur_btn_borrar" style="display:none">Borrar</button>
      <button type="button" class="btn btn-success" id="tur_btn_guardar">Guardar el turno</button>
    </div>
  </div>
</div>
</div>
