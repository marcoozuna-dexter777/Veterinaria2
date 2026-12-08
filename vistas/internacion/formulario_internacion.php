<?php
/* Fragmento: lo incluye vistas/internacion/index.php. Pedido directo por URL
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

$cat_i = new Catalogos();

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalint .req::after { content:" *"; color:#dc2626; }
  #int_masc_resultados, #int_prod_resultados { z-index:6; width:100%; max-height:22rem; overflow:auto; }
  #modalint table td, #modalint table th { font-size:.85rem; vertical-align:middle; }
  #modalint textarea { min-height:5rem; }

  .ficha { background:#f8fafc; border:1px solid #e2e8f0; border-radius:.5rem; padding:.8rem 1rem; }
  .ficha .dato { display:inline-block; margin-right:1.4rem; }
  .ficha .dato small { display:block; color:#6b7280; font-size:.72rem; }
</style>

<div id="modalint" class="modal fade" tabindex="-1">
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">
  <div class="modal-content tw-h-full">

    <div class="modal-header">
      <h5 class="modal-title" id="int_titulo">Internación</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="int_form" autocomplete="off">
    <div class="modal-body tw-h-[calc(95vh-130px)] tw-overflow-y-auto">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
      <input type="hidden" id="int_codigo" value=""/>
      <input type="hidden" id="int_numero" value=""/>
      <input type="hidden" id="int_estado_actual" value=""/>

      <div id="int_aviso" class="alert small" style="display:none"></div>

      <!-- ============================================================
           LA INTERNACION
           ============================================================ -->
      <div class="row g-3 mb-3">
        <div class="col-md-5 position-relative">
          <label class="form-label req" for="int_masc_buscar">Mascota</label>
          <input type="text" class="form-control" id="int_masc_buscar"
                 placeholder="Nombre de la mascota, del dueño, documento, teléfono o microchip…">
          <div id="int_masc_resultados" class="list-group position-absolute"></div>
          <input type="hidden" id="int_codmasc" value=""/>
        </div>

        <div class="col-md-3">
          <label class="form-label" for="int_ingreso">Ingreso</label>
          <input type="datetime-local" class="form-control" id="int_ingreso">
        </div>

        <div class="col-md-2">
          <label class="form-label" for="int_jaula">Jaula</label>
          <input type="text" class="form-control" id="int_jaula" maxlength="30" placeholder="A3">
        </div>

        <div class="col-md-2">
          <label class="form-label" for="int_peso">Peso (kg)</label>
          <input type="number" class="form-control" id="int_peso" min="0" step="0.001">
        </div>
      </div>

      <div class="ficha mb-3" id="int_ficha" style="display:none"></div>

      <div class="row g-3">
        <div class="col-md-3">
          <label class="form-label" for="int_vet">Veterinario</label>
          <select class="form-select" id="int_vet"><option value="">—</option></select>
        </div>
        <div class="col-md-9">
          <label class="form-label" for="int_motivo">Por qué se queda</label>
          <input type="text" class="form-control" id="int_motivo" maxlength="255">
        </div>
        <div class="col-md-6">
          <label class="form-label" for="int_diagnostico">Diagnóstico</label>
          <textarea class="form-control" id="int_diagnostico" maxlength="2000"></textarea>
        </div>
        <div class="col-md-6">
          <label class="form-label" for="int_observacion">Observación</label>
          <textarea class="form-control" id="int_observacion" maxlength="500"></textarea>
        </div>
      </div>

      <!-- Lo de abajo solo tiene sentido una vez que la internacion existe:
           un control o un tratamiento necesitan a que colgarse. -->
      <div id="int_bloque_guardada" style="display:none">

        <hr>

        <!-- ============================================================
             UN CONTROL  -  lo que se OBSERVA. No toca el stock.
             ============================================================ -->
        <h6 class="mb-2">Agregar un control</h6>
        <div class="row g-2 mb-2">
          <div class="col-md-2">
            <label class="form-label small mb-1" for="ev_fecha">Cuándo</label>
            <input type="datetime-local" class="form-control form-control-sm" id="ev_fecha">
          </div>
          <div class="col-md-1">
            <label class="form-label small mb-1" for="ev_temp">Temp. °C</label>
            <input type="number" class="form-control form-control-sm" id="ev_temp" min="20" max="50" step="0.1">
          </div>
          <div class="col-md-1">
            <label class="form-label small mb-1" for="ev_peso">Peso kg</label>
            <input type="number" class="form-control form-control-sm" id="ev_peso" min="0" step="0.001">
          </div>
          <div class="col-md-1">
            <label class="form-label small mb-1" for="ev_fc">F. card.</label>
            <input type="number" class="form-control form-control-sm" id="ev_fc" min="0" max="500">
          </div>
          <div class="col-md-1">
            <label class="form-label small mb-1" for="ev_fr">F. resp.</label>
            <input type="number" class="form-control form-control-sm" id="ev_fr" min="0" max="300">
          </div>
          <div class="col-md-1">
            <label class="form-label small mb-1" for="ev_come">Come</label>
            <select class="form-select form-select-sm" id="ev_come">
              <option value="">—</option><option value="BIEN">Bien</option>
              <option value="POCO">Poco</option><option value="NADA">Nada</option>
            </select>
          </div>
          <div class="col-md-2">
            <label class="form-label small mb-1" for="ev_animo">Ánimo</label>
            <select class="form-select form-select-sm" id="ev_animo">
              <option value="">—</option><option value="BIEN">Bien</option>
              <option value="DECAIDO">Decaído</option><option value="GRAVE">Grave</option>
            </select>
          </div>
          <div class="col-md-3 d-flex align-items-end">
            <button type="button" class="btn btn-sm btn-primary w-100" id="ev_agregar">Guardar el control</button>
          </div>
          <div class="col-12">
            <input type="text" class="form-control form-control-sm" id="ev_notas" maxlength="2000"
                   placeholder="Cómo pasó la noche, qué se observa…">
          </div>
        </div>

        <div class="table-responsive">
          <table class="table table-sm" id="tabla_int_ev">
            <thead class="table-light">
              <tr><th>Cuándo</th><th class="text-end">Temp.</th><th class="text-end">Peso</th>
                  <th class="text-end">F. card.</th><th class="text-end">F. resp.</th>
                  <th>Come</th><th>Ánimo</th><th>Notas</th><th>Veterinario</th><th style="width:3rem"></th></tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="int_pie_ev">Todavía no hay controles.</div>

        <hr>

        <!-- ============================================================
             UN TRATAMIENTO  -  lo que se HACE. Descuenta del deposito.
             ============================================================ -->
        <h6 class="mb-2">Agregar un tratamiento <span class="pista">(si lleva producto, sale del depósito en el acto)</span></h6>
        <div class="row g-2 mb-2">
          <div class="col-md-2">
            <label class="form-label small mb-1" for="tr_fecha">Cuándo</label>
            <input type="datetime-local" class="form-control form-control-sm" id="tr_fecha">
          </div>
          <div class="col-md-4">
            <label class="form-label small mb-1 req" for="tr_descripcion">Qué se le hizo</label>
            <input type="text" class="form-control form-control-sm" id="tr_descripcion" maxlength="200"
                   placeholder="Suero, curación, antibiótico…">
          </div>
          <div class="col-md-2">
            <label class="form-label small mb-1" for="tr_dosis">Dosis</label>
            <input type="text" class="form-control form-control-sm" id="tr_dosis" maxlength="100"
                   placeholder="0,5 ml">
          </div>
          <div class="col-md-2">
            <label class="form-label small mb-1" for="tr_via">Vía</label>
            <select class="form-select form-select-sm" id="tr_via">
              <option value="">—</option><option value="ORAL">Oral</option><option value="IM">IM</option>
              <option value="IV">IV</option><option value="SC">SC</option>
              <option value="TOPICA">Tópica</option><option value="OTRA">Otra</option>
            </select>
          </div>
          <div class="col-md-2">
            <label class="form-label small mb-1" for="tr_vet">Veterinario</label>
            <select class="form-select form-select-sm" id="tr_vet"><option value="">—</option></select>
          </div>

          <div class="col-md-2">
            <label class="form-label small mb-1" for="tr_almacen">Depósito</label>
            <select class="form-select form-select-sm" id="tr_almacen">
              <option value="">Sin producto</option>
              <?php opciones($cat_i->almacenes()); ?>
            </select>
          </div>
          <div class="col-md-4 position-relative">
            <label class="form-label small mb-1" for="tr_prod_buscar">Producto</label>
            <input type="text" class="form-control form-control-sm" id="tr_prod_buscar" disabled
                   placeholder="Elegí primero el depósito…">
            <div id="int_prod_resultados" class="list-group position-absolute"></div>
            <input type="hidden" id="tr_codigo_producto" value=""/>
          </div>
          <div class="col-md-2">
            <label class="form-label small mb-1" for="tr_cantidad">Cantidad</label>
            <input type="number" class="form-control form-control-sm" id="tr_cantidad" min="0" step="0.0001">
          </div>
          <div class="col-md-2 d-flex align-items-end">
            <div class="form-check">
              <input class="form-check-input" type="checkbox" id="tr_facturable" checked>
              <label class="form-check-label small" for="tr_facturable">Se le cobra</label>
            </div>
          </div>
          <div class="col-md-2 d-flex align-items-end">
            <button type="button" class="btn btn-sm btn-primary w-100" id="tr_agregar">Guardar</button>
          </div>
          <div class="col-12"><div class="pista" id="tr_pista_stock"></div></div>
        </div>

        <div class="table-responsive">
          <table class="table table-sm" id="tabla_int_tr">
            <thead class="table-light">
              <tr><th>Cuándo</th><th>Qué se le hizo</th><th>Producto</th>
                  <th class="text-end">Cantidad</th><th>Dosis</th><th>Vía</th>
                  <th>Stock</th><th>Se cobra</th><th>Veterinario</th><th style="width:3rem"></th></tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="pista" id="int_pie_tr">Todavía no hay tratamientos.</div>

        <hr>

        <!-- ============================================================
             EL ALTA
             ============================================================ -->
        <div id="int_bloque_alta">
          <h6 class="mb-2">Dar el alta</h6>
          <div class="row g-2">
            <div class="col-md-2">
              <label class="form-label small mb-1" for="al_estado">Cómo egresa</label>
              <select class="form-select form-select-sm" id="al_estado">
                <option value="ALTA">De alta</option>
                <option value="DERIVADO">Derivado</option>
                <option value="FALLECIDO">Falleció</option>
              </select>
            </div>
            <div class="col-md-2">
              <label class="form-label small mb-1" for="al_fecha">Cuándo</label>
              <input type="datetime-local" class="form-control form-control-sm" id="al_fecha">
            </div>
            <div class="col-md-2">
              <label class="form-label small mb-1" for="al_peso">Peso de salida (kg)</label>
              <input type="number" class="form-control form-control-sm" id="al_peso" min="0" step="0.001">
            </div>
            <div class="col-md-6">
              <label class="form-label small mb-1" for="al_indicaciones">Indicaciones para el dueño</label>
              <input type="text" class="form-control form-control-sm" id="al_indicaciones" maxlength="2000">
            </div>
          </div>
          <div class="pista mt-1">
            Si egresa como <b>Falleció</b>, la ficha de la mascota queda marcada: si no, seguiría apareciendo
            en los avisos de vacunas.
          </div>
        </div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="int_btn_anular" style="display:none">Anular</button>
      <button type="button" class="btn btn-warning" id="int_btn_alta"   style="display:none">Dar el alta</button>
      <button type="button" class="btn btn-success btn-lg" id="int_btn_guardar">Internar</button>
    </div>
    </form>
  </div>
</div>
</div>
