<?php
/* Fragmento: lo incluye vistas/vacunas/index.php. Pedido directo por URL no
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

<div id="modalapl" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-lg">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="apl_titulo">Aplicar vacuna o desparasitación</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body">
      <div id="apl_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3">

        <div class="col-md-12 position-relative">
          <label class="form-label req" for="apl_masc_buscar">Mascota</label>
          <input type="text" class="form-control" id="apl_masc_buscar"
                 placeholder="Nombre de la mascota, del dueño, documento, teléfono o microchip…">
          <div id="apl_masc_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="apl_codmasc" value=""/>
          <div class="pista" id="apl_masc_elegida">—</div>
        </div>

        <div class="col-md-6">
          <label class="form-label req" for="apl_tipo">Qué se aplica</label>
          <select class="form-select" id="apl_tipo"></select>
          <div class="pista" id="apl_tipo_pista">El intervalo sale del catálogo y se puede cambiar.</div>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="apl_fecha">Fecha</label>
          <input type="date" class="form-control" id="apl_fecha">
        </div>

        <div class="col-md-3">
          <label class="form-label" for="apl_proxima">Próxima</label>
          <input type="date" class="form-control" id="apl_proxima">
          <div class="pista">Se propone sola.</div>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="apl_vet">Veterinario</label>
          <select class="form-select" id="apl_vet"><option value="">—</option></select>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="apl_lote">Lote de la vacuna</label>
          <input type="text" class="form-control" id="apl_lote" maxlength="50">
          <div class="pista">Por trazabilidad: si después hay un problema con un lote, hay que saber a quién se le puso.</div>
        </div>

        <div class="col-md-12">
          <label class="form-label" for="apl_observacion">Observación</label>
          <input type="text" class="form-control" id="apl_observacion" maxlength="255">
        </div>
      </div>

      <div class="pista mt-3">
        La próxima fecha queda <b>congelada</b>: si mañana cambia el intervalo del catálogo,
        esta aplicación conserva la fecha con la que se le dijo al dueño que volviera.
      </div>

      <!-- Lo que esa mascota ya tiene: evita aplicar dos veces lo mismo. -->
      <div id="apl_historial" class="mt-3" style="display:none">
        <h6 class="mb-2">Lo que ya tiene esta mascota</h6>
        <div class="table-responsive">
          <table class="table table-sm table-bordered" id="tabla_apl_hist">
            <thead class="table-light">
              <tr><th>Qué</th><th>Última vez</th><th>Le toca</th><th>Situación</th></tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-success" id="apl_btn_guardar">Registrar la aplicación</button>
    </div>
  </div>
</div>
</div>
