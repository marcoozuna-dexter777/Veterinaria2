<!--start back-to-top-->
<button onclick="topFunction()" class="btn btn-danger btn-icon" id="back-to-top">
    <i class="ri-arrow-up-line"></i>
</button>
<!--end back-to-top-->

<!-- JAVASCRIPT -->
<script src="../../assets/libs/bootstrap/js/bootstrap.bundle.min.js"></script>
<script src="../../assets/libs/simplebar/simplebar.min.js"></script>
<script src="../../assets/libs/node-waves/waves.min.js"></script>
<script src="../../assets/libs/feather-icons/feather.min.js"></script>
<script src="../../assets/js/pages/plugins/lord-icon-2.1.0.js"></script>
<!-- plugins.js y app.js llevan ?v= con la fecha del archivo. Sin eso el
     navegador se queda con la copia vieja en cache y los arreglos que se
     les hagan no se ven hasta que alguien limpie la cache a mano. -->
<script src="../../assets/js/plugins.js?v=<?php echo @filemtime(__DIR__ . '/../../assets/js/plugins.js'); ?>"></script>

<script src="https://code.jquery.com/jquery-3.6.0.min.js" integrity="sha256-/xUj+3OJU5yExlq6GSYGSHk7tPXikynS7ogEvDej/m4=" crossorigin="anonymous"></script>

<!--datatable js-->
<script src="https://cdn.datatables.net/1.11.5/js/jquery.dataTables.min.js"></script>
<script src="https://cdn.datatables.net/1.11.5/js/dataTables.bootstrap5.min.js"></script>
<script src="https://cdn.datatables.net/responsive/2.2.9/js/dataTables.responsive.min.js"></script>
<script src="https://cdn.datatables.net/buttons/2.2.2/js/dataTables.buttons.min.js"></script>
<script src="https://cdn.datatables.net/buttons/2.2.2/js/buttons.print.min.js"></script>
<script src="https://cdn.datatables.net/buttons/2.2.2/js/buttons.html5.min.js"></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/pdfmake/0.1.53/vfs_fonts.js"></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/pdfmake/0.1.53/pdfmake.min.js"></script>
<script src="https://cdnjs.cloudflare.com/ajax/libs/jszip/3.1.3/jszip.min.js"></script>

<!-- Sweet Alerts js -->
<script src="../../assets/libs/sweetalert2/sweetalert2.min.js"></script>
<!-- Sweet alert init js-->
<script src="../../assets/js/pages/sweetalerts.init.js"></script>

 <!-- prismjs plugin -->
 <script src="../../assets/libs/prismjs/prism.js"></script>

<!-- Lord Icon -->
<script src="https://cdn.lordicon.com/libs/mssddfmo/lord-icon-2.1.0.js"></script>

<script src="https://cdn.jsdelivr.net/npm/select2@4.1.0-rc.0/dist/js/select2.min.js"></script>

<!-- Modal Js -->
<script src="../../assets/js/pages/modal.init.js"></script>
<!-- App js -->
<script src="../../assets/js/app.js?v=<?php echo @filemtime(__DIR__ . '/../../assets/js/app.js'); ?>"></script>

<!-- Cambiar la contrasena. El modal lo pone header.php; esto es lo que lo
     atiende. Va aca, al final, porque necesita jQuery y SweetAlert, que se
     cargan mas arriba en este mismo archivo. -->
<!-- Vuelve los combos de estado a su valor por defecto al dar de alta.
     Lo usan las pantallas en lugar de $('#codesta').val(''). -->
<script src="../html/estado_defecto.js?v=<?php echo @filemtime(__DIR__ . '/estado_defecto.js'); ?>"></script>
<script src="../html/cambiar_contrasena.js?v=<?php echo @filemtime(__DIR__ . '/cambiar_contrasena.js'); ?>"></script>
<script src="../html/cambiar_foto.js?v=<?php echo @filemtime(__DIR__ . '/cambiar_foto.js'); ?>"></script>
<script src="../html/vistas_grilla.js?v=<?php echo @filemtime(__DIR__ . '/vistas_grilla.js'); ?>"></script>

