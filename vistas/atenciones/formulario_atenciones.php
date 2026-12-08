<?php
/* Fragmento: lo incluye vistas/atenciones/index.php. Pedido directo por URL
   no tiene conexion.php cargado y moriria con un fatal que XAMPP imprime
   con la ruta absoluta del servidor. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat_at = new Catalogos();

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalat .req::after, #modalhist .req::after { content:" *"; color:#dc2626; }
  .pista { font-size:.8rem; color:#64748b; }

  #modalat table td, #modalat table th,
  #modalhist table td, #modalhist table th { font-size:.85rem; vertical-align:middle; }

  #at_masc_resultados, #at_prod_resultados,
  #hist_masc_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }

  #modalat textarea { min-height:5.5rem; }
  #tabla_at_consumo input { text-align:right; }

  .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  .kpi small { display:block; color:#6b7280; }
  .kpi b { font-size:1.05rem; }

  /* La ficha de la mascota, arriba de todo: es lo primero que mira el
     veterinario antes de tocar al animal. */
  .ficha { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.8rem 1rem; }
  .ficha .dato { display:inline-block; margin-right:1.4rem; }
  .ficha .dato small { display:block; color:#6b7280; font-size:.72rem; }

  .txt-atrasada { color:#b91c1c; font-weight:600; }
  .txt-hoy      { color:#b45309; font-weight:600; }
  .fila-atrasada{ background:#fee2e2; }
</style>

<div id="modalat" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="at_titulo">Atención</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="at_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="codigo_atencion" value=""/>
      <input type="hidden" id="at_numero" value=""/>
      <input type="hidden" id="at_codigo_turno" value=""/>

      <div id="at_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           LA MASCOTA
           ============================================================ -->
      <div class="row g-3 mb-3">
        <div class="col-md-5 position-relative">
          <label class="form-label req" for="at_masc_buscar">Mascota</label>
          <input type="text" class="form-control" id="at_masc_buscar"
                 placeholder="Nombre de la mascota, del dueño, documento, teléfono o microchip…">
          <div id="at_masc_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="at_codmasc" value=""/>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="at_vet">Veterinario</label>
          <select class="form-select" id="at_vet"><option value="">—</option></select>
        </div>

        <div class="col-md-2">
          <label class="form-label" for="at_fecha">Fecha</label>
          <input type="date" class="form-control" id="at_fecha">
        </div>

        <div class="col-md-2">
          <label class="form-label" for="at_hora">Hora</label>
          <input type="time" class="form-control" id="at_hora">
        </div>
      </div>

      <div class="ficha mb-3" id="at_ficha" style="display:none"></div>

      <!-- ============================================================
           LA CONSULTA
           ============================================================ -->
      <div class="row g-3">
        <div class="col-md-8">
          <label class="form-label" for="at_motivo">Motivo de la consulta</label>
          <input type="text" class="form-control" id="at_motivo" maxlength="255"
                 placeholder="Por qué lo trajeron">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="at_peso">Peso (kg)</label>
          <input type="number" class="form-control" id="at_peso" min="0" step="0.001">
        </div>
        <div class="col-md-2">
          <label class="form-label" for="at_temp">Temp. (°C)</label>
          <input type="number" class="form-control" id="at_temp" min="20" max="50" step="0.1">
        </div>

        <div class="col-md-6">
          <label class="form-label" for="at_anamnesis">Anamnesis</label>
          <textarea class="form-control" id="at_anamnesis" maxlength="2000"
                    placeholder="Lo que cuenta el dueño"></textarea>
        </div>
        <div class="col-md-6">
          <label class="form-label" for="at_diagnostico">Diagnóstico</label>
          <textarea class="form-control" id="at_diagnostico" maxlength="2000"></textarea>
        </div>

        <div class="col-md-6">
          <label class="form-label" for="at_tratamiento">Tratamiento</label>
          <textarea class="form-control" id="at_tratamiento" maxlength="2000"></textarea>
        </div>
        <div class="col-md-6">
          <label class="form-label" for="at_indicaciones">Indicaciones para el dueño</label>
          <textarea class="form-control" id="at_indicaciones" maxlength="2000"
                    placeholder="Lo que se lleva por escrito"></textarea>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="at_proximo">Próximo control</label>
          <input type="date" class="form-control" id="at_proximo">
        </div>
        <div class="col-md-9">
          <label class="form-label" for="at_observacion">Observación</label>
          <input type="text" class="form-control" id="at_observacion" maxlength="500">
        </div>
      </div>

      <hr>

      <!-- ============================================================
           CONSUMO INTERNO

           Sale del deposito dentro de la MISMA transaccion que la
           atencion: si una ampolla no puede salir, no se guarda nada.
           ============================================================ -->
      <h6 class="mb-2">Lo que se usó (sale del depósito)</h6>

      <div class="row g-2 mb-2">
        <div class="col-md-3">
          <label class="form-label small mb-1" for="at_almacen">Depósito</label>
          <select class="form-select form-select-sm" id="at_almacen">
            <option value="">Elegí…</option>
            <?php opciones($cat_at->almacenes()); ?>
          </select>
        </div>
        <div class="col-md-5 position-relative">
          <label class="form-label small mb-1" for="at_prod_buscar">Agregar producto</label>
          <input type="text" class="form-control form-control-sm" id="at_prod_buscar" disabled
                 placeholder="Jeringa, ampolla, gasa…">
          <div id="at_prod_resultados" class="list-group position-absolute"></div>
        </div>
        <div class="col-md-4 d-flex align-items-end">
          <div class="pista">Opcional. Si no se usó nada del depósito, dejalo vacío.</div>
        </div>
      </div>

      <div class="table-responsive">
        <table class="table table-sm" id="tabla_at_consumo">
          <thead class="table-light">
            <tr>
              <th>Producto</th><th>Unidad</th>
              <th class="text-end" style="width:8rem">Cantidad</th>
              <th class="text-end" style="width:7rem">Hay</th>
              <th>Observación</th>
              <th style="width:3rem"></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="at_pie_consumo">No se usó nada del depósito.</div>

      <hr>

      <!-- ============================================================
           APLICACIONES
           ============================================================ -->
      <div class="d-flex align-items-center mb-2">
        <h6 class="mb-0">Vacunas y desparasitaciones aplicadas</h6>
        <button type="button" class="btn btn-sm btn-soft-primary ms-auto" id="at_btn_aplicacion">
          + agregar
        </button>
      </div>

      <div class="table-responsive">
        <table class="table table-sm" id="tabla_at_aplic">
          <thead class="table-light">
            <tr>
              <th>Qué</th>
              <th style="width:11rem">Próxima</th>
              <th style="width:12rem">Lote</th>
              <th>Observación</th>
              <th style="width:3rem"></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
      <div class="pista" id="at_pie_aplic">No se aplicó nada.</div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="at_btn_anular"  style="display:none">Anular</button>
      <button type="button" class="btn btn-success btn-lg" id="at_btn_guardar">Guardar la atención</button>
    </div>
    </form>
  </div>
</div>
</div>


<!-- =========================================================================
     LA HISTORIA DE UNA MASCOTA

     Ficha, atenciones, aplicaciones y la curva de peso. Es la pantalla que
     el veterinario mira ANTES de tocar al animal.
     ========================================================================= -->
<div id="modalhist" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="hist_titulo">Historia clínica</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">

      <div class="position-relative mb-3">
        <label class="form-label" for="hist_masc_buscar">Buscar mascota</label>
        <input type="text" class="form-control" id="hist_masc_buscar"
               placeholder="Nombre de la mascota, del dueño, documento, teléfono o microchip…">
        <div id="hist_masc_resultados" class="list-group position-absolute"></div>
      </div>

      <div id="hist_contenido" style="display:none">

        <div class="ficha mb-3" id="hist_ficha"></div>

        <div class="row g-3">
          <div class="col-lg-7">
            <h6 class="mb-2">Atenciones</h6>
            <div class="table-responsive">
              <table class="table table-sm table-hover" id="tabla_hist_at">
                <thead class="table-light">
                  <tr><th>Nº</th><th>Fecha</th><th>Veterinario</th><th>Motivo</th>
                      <th>Diagnóstico</th><th class="text-end">Peso</th></tr>
                </thead>
                <tbody></tbody>
              </table>
            </div>
            <div class="pista" id="hist_pie_at"></div>
          </div>

          <div class="col-lg-5">
            <h6 class="mb-2">Vacunas y desparasitaciones</h6>
            <div class="table-responsive">
              <table class="table table-sm" id="tabla_hist_ap">
                <thead class="table-light">
                  <tr><th>Qué</th><th>Última vez</th><th>Le toca</th><th>Situación</th></tr>
                </thead>
                <tbody></tbody>
              </table>
            </div>

            <h6 class="mb-2 mt-3">Cómo fue cambiando el peso</h6>
            <div class="table-responsive" style="max-height:16rem;overflow:auto">
              <table class="table table-sm" id="tabla_hist_peso">
                <thead class="table-light"><tr><th>Fecha</th><th class="text-end">Peso (kg)</th><th class="text-end">Cambio</th></tr></thead>
                <tbody></tbody>
              </table>
            </div>
            <div class="pista" id="hist_pie_peso"></div>
          </div>
        </div>
      </div>

      <div id="hist_vacio" class="text-center text-muted py-5">
        Buscá una mascota para ver su historia.
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-primary" id="hist_btn_atender" style="display:none">
        Nueva atención para esta mascota
      </button>
    </div>
  </div>
</div>
</div>
