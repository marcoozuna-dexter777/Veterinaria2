  <div class="modal fade" id="modalprov" tabindex="-1" aria-labelledby="extraLargeModalLabel" aria-hidden="true">
        <div class="modal-dialog modal-xl">
                 <div class="modal-content">
            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo"></h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>
             TODO:Formulario de Mantenimiento 
            <form method="post" id="prov_form">
                <div class="modal-body">
                <input type="hidden" name="codprov" id="codprov"/>
                <input type="hidden" name="codususe" id="codususe" value="<?php echo $_SESSION["codusu"]?>"/>
                    <div class="row gy-2">
                             <div class="container">
                        <div class="row">
                             Componente 1 
                            <div class="col-md-6">
                                <label for="nomprov" class="form-label">Nombre</label>
                                <input type="text" class="form-control" id="nomprov" name="nomprov" required>
                            </div>
                             Componente 2 
                            <div class="col-md-6">
                                <label for="contacto" class="form-label">Contacto</label>
                                <input type="text" class="form-control" id="contacto" name="contacto" required>
                            </div>
                       
                   
                             Componente 3 
                            <div class="col-md-4">
                                <label for="telefono" class="form-label">Teléfono</label>
                                <input type="tel" class="form-control" id="telefono" name="telefono" required>
                            </div>
                             Componente 4 
                            <div class="col-md-8">
                                <label for="email" class="form-label">Email</label>
                                <input type="text" class="form-control" id="email" name="email" required>
                            </div>
                            <div class="col-md-8">
                                <label for="direccion" class="form-label">Dirección</label>
                                <input type="text" class="form-control" id="direccion" name="direccion" required>
                            </div>
  
                            
                 <div class="col-md-3">
  <label class="form-label">Ciudad</label>
  <select class="form-select" id="codciu" name="codciu" required>
    <option selected disabled value="">Seleccione estado</option>
    <?php
    $conn = conexion_sqlsrv();   /* usuario y contrasena en conexion/credenciales.php */
    if ($conn === false) { die(print_r(sqlsrv_errors(), true)); }

    // Traemos código y nombre
    $sql = "select codciu,nomciu from ciudad";
    $stmt = sqlsrv_query($conn, $sql);
    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      // value = código, texto = nombre
      echo '<option value="' . htmlspecialchars($row['codciu']) . '">' . htmlspecialchars($row['nomciu']) . '</option>';
    }
    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
</div>                         
                            
               <div class="col-md-3">
  <label class="form-label">Estado</label>
  <select class="form-select" id="codesta" name="codesta" required>
    <option selected disabled value="">Seleccione estado</option>
    <?php
    $conn = conexion_sqlsrv();   /* usuario y contrasena en conexion/credenciales.php */
    if ($conn === false) { die(print_r(sqlsrv_errors(), true)); }

    // Traemos código y nombre
    $sql = "SELECT codesta, nomesta FROM estados";
    $stmt = sqlsrv_query($conn, $sql);
    while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
      // value = código, texto = nombre
      echo '<option value="' . htmlspecialchars($row['codesta']) . '">' . htmlspecialchars($row['nomesta']) . '</option>';
    }
    sqlsrv_free_stmt($stmt);
    sqlsrv_close($conn);
    ?>
  </select>
  <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
</div>                           
                            
                            
 
   <div class="col-md-4">
        <label for="CodigoPostal" class="form-label">Código Postal</label>
        <input type="text" class="form-control" id="CodigoPostal" name="CodigoPostal">
  </div>   
  <div class="col-md-6">
        <label for="pais" class="form-label">País</label>
        <input type="text" class="form-control" id="pais" name="pais" required>
  </div> 
   <div class="col-md-4">
        <label for="ruc" class="form-label">RUC</label>
        <input type="text" class="form-control" id="ruc" name="ruc" required>
  </div> 
   
   <div class="col-md-6">
        <label for="SitioWeb" class="form-label">Sitio Web</label>
        <input type="text" class="form-control" id="sitioWeb" name="sitioWeb">
  </div> 


                         </div>
                    </div>

               
                <div class="modal-footer">
                    <button type="reset" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                    <button type="submit" name="action" value="add" class="btn btn-primary ">Guardar</button>
                </div>
            </form>
        </div>

  </div>
</div>