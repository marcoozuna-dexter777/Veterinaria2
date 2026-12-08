<table id="tabla_datos" class="display" style="width:100%"></table>
<button id="btnRefrescar">Actualizar encabezados y datos</button>

<script src="https://code.jquery.com/jquery-3.6.0.min.js"></script>
<script src="https://cdn.datatables.net/1.13.6/js/jquery.dataTables.min.js"></script>
<script>
  let tabla;

  function initTable() {
    $.ajax({
      url: 'index.php',
      method: 'GET',
      dataType: 'json'
    }).done(function(res) {
      // Si ya existe, destrúyela
      if (tabla) {
        tabla.clear().destroy();
        $('#tabla_datos').empty();
      }
      // Crea la DataTable con la definición dinámica
      tabla = $('#tabla_datos').DataTable({
        columns: res.columns,
        data: res.data
      });
    });
  }

  $(document).ready(function(){
    initTable();

    // Refrescar al pulsar el botón
    $('#btnRefrescar').on('click', function(){
      initTable();
    });
  });
</script>


