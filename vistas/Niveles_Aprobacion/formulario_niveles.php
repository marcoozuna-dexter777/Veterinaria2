<?php
/* Fragmento: lo incluye vistas/Niveles_Aprobacion/index.php. Pedido por URL
   no tiene conexion.php cargado y moriria con un fatal que muestra la ruta
   absoluta del archivo. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

$cat = new Catalogos();

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<div id="modalniv" class="modal fade" tabindex="-1"
     data-firmas-catalogos='<?php echo htmlspecialchars(json_encode($cat->firmas()), ENT_QUOTES, "UTF-8"); ?>'>
<div class="modal-dialog modal-lg m-auto">
    <div class="modal-content">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo"></h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>

         <form method="post" id="niv_form" autocomplete="off">
       <div class="modal-body">
                <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>
                <input type="hidden" id="codigo_nivel" name="codigo_nivel"/>

<div class="tw-p-2">
    <header class="tw-mb-4">
      <h3 class="tw-text-lg tw-font-semibold tw-text-gray-800 dark:tw-text-gray-200 tw-mb-1">
        Nivel de Aprobación
      </h3>
      <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
        Cada nivel lo responde un rol. El 1 aprueba primero, el 2 después, y así.
        Alcanza con que responda una persona de ese rol.
      </p>
    </header>

<div class="tw-grid tw-grid-cols-1 md:tw-grid-cols-3 tw-gap-4">

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="nivel">
            Nivel <span class="tw-text-red-500">*</span>
          </label>
          <!-- Es la POSICION en el circuito, no un codigo: el 1 responde
               primero. Dos niveles vigentes no pueden compartir numero y eso
               lo controla el procedimiento, no solo esta pantalla. -->
          <input
            type="number" min="1" step="1"
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="nivel"
            name="nivel"
            required
          />
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Indique un número mayor que cero.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="nomnivel">
            Nombre <span class="tw-text-red-500">*</span>
          </label>
          <input
            type="text" maxlength="100"
            placeholder="Jefe de Área, Gerencia…"
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="nomnivel"
            name="nomnivel"
            required
          />
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Escriba un nombre.</div>
        </div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codrol">
            Rol que aprueba <span class="tw-text-red-500">*</span>
          </label>
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codrol"
            name="codrol"
            required
>
            <option selected disabled value="">Seleccione un rol</option>
            <?php opciones($cat->roles()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione un rol.</div>
        </div>

      </div>

      <!-- ==================================================================
           SUPLENTE

           Para que sirve: nadie puede aprobar un documento que cargo el
           mismo. Si el unico usuario con el rol de este nivel es justamente
           el que cargo la compra, el circuito se queda sin salida y la orden
           no la puede firmar nadie, en todo el sistema. Paso de verdad con
           la OC-001001.

           El suplente firma ESE nivel y SOLO en ese caso: mientras haya
           alguien con el rol, firma esa persona y el suplente ni se entera.
           Tampoco puede firmar lo que cargo el, igual que todos.

           Vacio es una respuesta valida: significa "este nivel siempre va a
           tener varias personas con el rol". Si resulta que no, el sistema
           no deja enviar el documento y lo dice al enviarlo, no despues.
           ================================================================== -->
      <div class="tw-mt-4 tw-rounded-lg tw-border tw-border-gray-200 dark:tw-border-gray-700 tw-p-4">
        <div class="tw-flex tw-flex-col md:tw-w-1/3">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codusu_suplente">
            Suplente
          </label>
          <select
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codusu_suplente"
            name="codusu_suplente"
          >
            <option value="">Sin suplente</option>
            <?php opciones($cat->usuarios_activos()); ?>
          </select>
        </div>
        <p class="tw-text-xs tw-text-gray-500 dark:tw-text-gray-400 tw-mt-2 tw-mb-0">
          Firma este nivel <strong>sólo</strong> cuando el único que tiene el rol es
          quien cargó el documento. Elegí a alguien que esté por encima o al
          costado de ese rol: si el suplente le responde a quien compra, la
          firma no controla nada.
        </p>
      </div>
</div>

      </div>
<!-- Footer -->
<div class="tw-flex tw-items-center tw-justify-end tw-px-6 tw-py-4 tw-border-t tw-space-x-3">

  <!-- Eliminar da de baja el nivel, no lo borra: las solicitudes que ya
       pasaron por el tienen que poder seguir mostrando por donde pasaron.
       Arranca oculto porque en un alta no hay nada que dar de baja. -->
  <button type="button" id="btneliminar" style="display:none"
    class="tw-mr-auto tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-red-600 hover:tw-bg-red-700">
    Eliminar
  </button>

  <button type="button" id="btncancelar" data-bs-dismiss="modal"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-gray-700 dark:tw-text-gray-300 tw-bg-white dark:tw-bg-transparent tw-border hover:tw-bg-gray-50 dark:hover:tw-bg-gray-700">
    Cancelar
  </button>
  <button type="submit" id="btnguardar"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-primary hover:tw-bg-primary/90">
    Guardar Cambios
  </button>
</div>

</form>
</div>
</div>
</div>
