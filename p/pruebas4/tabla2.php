<!DOCTYPE html>
<html>
<head>
    <title>Dropdown en Tabla</title>
<!--<style>
    table {
        width: 100%;
    }
    th, td {
        padding: 8px;
        text-align: left;
        position: relative;
    }
    .dropdown-content {
         display: none;
        position: absolute;
        background-color: #f9f9f9;
        min-width: 200px;
        box-shadow: 0px 8px 16px 0px rgba(0,0,0,0.2);
        padding: 10px;
        z-index: 1;
    }

     th:hover .dropdown-content {
        display: block;
    }
    th .dropdown-content input[type="text"], th .dropdown-content button {
        width: 100%;
        padding: 5px;
        margin-top: 5px;
    }
</style>-->
</head>
<body>

    <table class="table table-nowrap" id="tabla_datos" name="USUARIOS">
        <thead>
            <tr>
               <?php 
  $serverName = "localhost";
$connectionOptions = array(
    "Database" => "Veterinaria",
    "Uid" => "sa",
    "PWD" => "16993845"
);
$conn = sqlsrv_connect($serverName, $connectionOptions);

if($conn === false) {
    die(print_r(sqlsrv_errors(), true));
}

// Realizar la consulta
$sql = "SELECT dbo.campos.nomcampver
FROM     dbo.campos INNER JOIN
dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
WHERE  (dbo.tabla.nomtab = 'USUARIOS' and dbo.campos.estado='SI')";
$stmt = sqlsrv_query($conn, $sql);

if($stmt === false) {
    die(print_r(sqlsrv_errors(), true));
}             
               
               $results = array();
while($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
    $results[] = $row;
}

// Crear cabeceras de columna con los resultados
foreach ($results as $row) {
    echo '<style>
    table {
        width: 100%;
    }
    th, td {
        padding: 8px;
        text-align: left;
        position: relative;
    }
    .dropdown-content {
         display: none;
        position: absolute;
        background-color: #f9f9f9;
        min-width: 200px;
        box-shadow: 0px 8px 16px 0px rgba(0,0,0,0.2);
        padding: 10px;
        z-index: 1;
    }

     th:hover .dropdown-content {
        display: block;
    }
//    th .dropdown-content input[type="text"], th .dropdown-content button {
//        width: 100%;
//        padding: 5px;
//        margin-top: 5px;
//    }
</style>'
    . '<th onclick="mostrarDropdown(this)">';
    foreach ($row as $value) {
        echo htmlspecialchars($value) . " ";
    }
    echo "</th>";
    echo '  <div id="dropdown" class="dropdown-content">
              <input type="radio" name="mema" value="desc" id="mayormenor"> 
                            <label for="mayormenor">Mayor a Menor</label> 
                            <br>
                            <input type="radio" name="mema" value="asc" id="menormayor">
                            <label for="menormayor">Menor a Mayor</label> 
                            <br>
                             <center><select name="filtro" id="filtro">
                                <option value="=">Es igual</option>
                                <option value="<>" selected>No es igual</option>
                                <option value="like">Contiene</option>
                                <option value=">">Mayor a</option>
                                <option value="<">Menor a</option>
                                <option value="()">Entre</option>
                                 </select> </center>
                            <br>
                            <center><label id="campos" name="campos">$value</label></center>
                            <input type="text" id="inputId" name="inputId" >
                            <br>
                            <input type="text" id="inputId2" name="inputId2" >
                            <br>
                            <script src="funciones3.js"></script> 
                            <button onclick="miFuncion1()">Aplicar Filtro</button>
                             <br>
                             <button onclick="filtrar(0)">Borrar Filtro</button>
    </div>';
}
?>
<!--    <div id="dropdown" class="dropdown-content">
              <input type="radio" name="mema" value="desc" id="mayormenor"> 
                            <label for="mayormenor">Mayor a Menor</label> 
                            <br>
                            <input type="radio" name="mema" value="asc" id="menormayor">
                            <label for="menormayor">Menor a Mayor</label> 
                            <br>
                             <center><select name="filtro" id="filtro">
                                <option value="=">Es igual</option>
                                <option value="<>" selected>No es igual</option>
                                <option value="like">Contiene</option>
                                <option value=">">Mayor a</option>
                                <option value="<">Menor a</option>
                                <option value="()">Entre</option>
                                 </select> </center>
                            <br>
                            <center><label id="campos" name="campos">CODIGO USUARIO</label></center>
                            <input type="text" id="inputId" name="inputId" >
                            <br>
                            <input type="text" id="inputId2" name="inputId2" >
                            <br>
                            <script src="funciones3.js"></script> 
                            <button onclick="miFuncion1()">Aplicar Filtro</button>
                             <br>
                             <button onclick="filtrar(0)">Borrar Filtro</button>
    </div>-->

    <script src="script.js"></script>
</body>
</html>
