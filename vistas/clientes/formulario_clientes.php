<?php
/* Fragmento: lo incluye vistas/clientes/index.php. Pedido directo por URL no
   tiene conexion.php cargado y moriria con un fatal que XAMPP imprime con la
   ruta absoluta del servidor. Mismo control que el resto de los modulos. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat = new Catalogos();

/* Token anti-CSRF, compartido con los otros modulos. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<style>
  #modalcli .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.6rem .9rem; }
  #modalcli .kpi small { display:block; color:#6b7280; }
  #modalcli .kpi b { font-size:1.05rem; }
  #modalcli table td, #modalcli table th { font-size:.85rem; vertical-align:middle; }
  #modalcli .req::after { content:" *"; color:#dc2626; }
  /* ====== EL SCROLL DEL MODAL ======

     `modal-dialog-scrollable` deja el cuerpo con scroll propio y el pie
     siempre a la vista, pero funciona solo si el cuerpo y el pie son hijos
     DIRECTOS de .modal-content: Bootstrap lo arma como columna flex y le da
     el scroll al cuerpo. Aca en medio hay un <form> que envuelve a los dos,
     asi que el unico hijo flexible es el form, que no tiene scroll ni limite
     de alto: crecia hasta 894px con la ventana en 694 y el pie -con Guardar-
     terminaba fuera de la pantalla. Al guardar aparecen mas campos abajo y
     quedaban igual de inalcanzables.

     La solucion es que el form se comporte como el contenedor que
     reemplaza: columna flex, sin alto minimo propio, y el scroll en el
     cuerpo. min-height:0 es la parte que no se puede omitir: sin eso un
     hijo flex no baja de su alto de contenido y sigue desbordando. */
  #modalcli .modal-content > form {
      display: flex;
      flex-direction: column;
      flex: 1 1 auto;
      min-height: 0;
      overflow: hidden;
  }
  #modalcli .modal-body { overflow-y: auto; min-height: 0; }
  #modalcli .modal-footer { flex-shrink: 0; }
</style>

<div id="modalcli" class="modal fade" tabindex="-1">
<div class="modal-dialog modal-xl modal-dialog-scrollable">
  <div class="modal-content">

    <div class="modal-header">
      <h5 class="modal-title" id="cli_titulo">Cliente</h5>
      <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
    </div>

    <form method="post" id="cli_form" autocomplete="off">
    <div class="modal-body">
      <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

      <!-- Vacio = alta. Con valor = edicion. -->
      <input type="hidden" id="codclie" value=""/>

      <div id="cli_aviso" class="alert small" style="display:none"></div>

      <div class="row g-3">
        <div class="col-md-6">
          <label class="form-label req" for="nomclie">Nombre y apellido</label>
          <input type="text" class="form-control" id="nomclie" maxlength="100"
                 placeholder="Como figura en el documento">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="codesta">Estado</label>
          <select class="form-select" id="codesta">
            <option value="">—</option>
            <?php opciones($cat->estados()); ?>
          </select>
        </div>

        <!-- ================= LOS DATOS FISCALES =================

             Antes acá había un solo campo, "Documento (CI o RUC)", un texto
             libre de 20 caracteres. Para emitir en Paraguay no alcanza: hay
             que saber SI es RUC o cédula, el dígito verificador va aparte, y
             la razón social no siempre es igual al nombre de la persona que
             viene al mostrador.

             La columna `documento` sigue existiendo en la base, pero ahora el
             procedimiento la ARMA a partir del RUC y el DV. Por eso no está
             en el formulario: un campo que se escribe solo y que alguien
             puede editar a mano son dos verdades distintas esperando
             separarse. El control de repetidos y el buscador de dueños de
             Mascotas siguen usándola, y siguen funcionando. -->
        <div class="col-12"><hr class="my-1"></div>

        <div class="col-md-3">
          <label class="form-label" for="tipo_documento">Tipo de documento</label>
          <select class="form-select" id="tipo_documento">
            <option value="">—</option>
            <option value="RUC">RUC</option>
            <option value="CI">Cédula de identidad</option>
            <option value="PAS">Pasaporte</option>
            <option value="SIN">Sin documento</option>
          </select>
        </div>
        <div class="col-md-3">
          <label class="form-label" for="ruc">Número</label>
          <input type="text" class="form-control" id="ruc" maxlength="20"
                 placeholder="Sin puntos ni guión">
          <div class="form-text" id="ruc_ayuda">No se puede repetir entre clientes activos.</div>
        </div>
        <div class="col-md-2">
          <label class="form-label" for="dv">Dígito verif.</label>
          <input type="text" class="form-control" id="dv" maxlength="1" inputmode="numeric">
          <div class="form-text" id="dv_ayuda">Solo para RUC.</div>
        </div>
        <div class="col-md-4">
          <label class="form-label" for="condicion_iva">Condición frente al IVA</label>
          <select class="form-select" id="condicion_iva">
            <option value="">—</option>
            <option value="CONTRIBUYENTE">Contribuyente</option>
            <option value="NO_CONTRIBUYENTE">No contribuyente</option>
            <option value="EXTERIOR">Del exterior</option>
          </select>
        </div>

        <div class="col-md-12">
          <label class="form-label" for="razon_social">Razón social</label>
          <input type="text" class="form-control" id="razon_social" maxlength="200"
                 placeholder="Como figura en el RUC. Si se deja vacía se usa el nombre.">
        </div>

        <div class="col-12"><hr class="my-1"></div>

        <div class="col-md-3">
          <label class="form-label" for="telclie">Teléfono</label>
          <input type="text" class="form-control" id="telclie" maxlength="25">
        </div>
        <div class="col-md-3">
          <label class="form-label" for="telclie2">Teléfono alternativo</label>
          <input type="text" class="form-control" id="telclie2" maxlength="25">
        </div>
        <div class="col-md-6">
          <label class="form-label" for="mailclie">Correo</label>
          <input type="email" class="form-control" id="mailclie" maxlength="100">
        </div>

        <div class="col-md-8">
          <label class="form-label" for="direclie">Dirección</label>
          <input type="text" class="form-control" id="direclie" maxlength="200">
        </div>
        <div class="col-md-4">
          <label class="form-label" for="codciu">Ciudad</label>
          <select class="form-select" id="codciu">
            <option value="">—</option>
            <?php opciones($cat->ciudades()); ?>
          </select>
        </div>

        <div class="col-12">
          <label class="form-label" for="cli_observacion">Observaciones</label>
          <textarea class="form-control" id="cli_observacion" rows="2" maxlength="500"></textarea>
        </div>
      </div>

      <!-- Las mascotas del cliente. Solo en edicion: en un alta todavia no
           hay cliente al que colgarlas. -->
      <div id="cli_bloque_mascotas" class="mt-4" style="display:none">
        <div class="d-flex align-items-center mb-2">
          <h6 class="mb-0">Mascotas</h6>
          <span class="badge bg-secondary ms-2" id="cli_cant_mascotas">0</span>
        </div>
        <div class="table-responsive">
          <table class="table table-sm table-hover" id="tabla_cli_mascotas">
            <thead class="table-light">
              <tr>
                <th>Nombre</th><th>Especie</th><th>Raza</th>
                <th>Sexo</th><th>Nacimiento</th><th></th>
              </tr>
            </thead>
            <tbody></tbody>
          </table>
        </div>
        <div class="form-text">
          Para dar de baja un cliente primero hay que pasar sus mascotas a otro dueño o darlas de baja.
        </div>
      </div>

      <!-- Auditoria: quien lo cargo y quien lo toco por ultima vez. -->
      <div class="row g-2 mt-3" id="cli_auditoria" style="display:none">
        <div class="col-md-6"><div class="kpi"><small>Alta</small><b id="cli_k_alta">—</b></div></div>
        <div class="col-md-6"><div class="kpi"><small>Última modificación</small><b id="cli_k_mod">—</b></div></div>
      </div>
    </div>

    <div class="modal-footer">
      <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
      <button type="button" class="btn btn-danger"  id="cli_btn_eliminar" style="display:none">Dar de baja</button>
      <button type="button" class="btn btn-primary" id="cli_btn_guardar">Guardar</button>
    </div>
    </form>
  </div>
</div>
</div>
