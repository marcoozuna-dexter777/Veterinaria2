<?php
// Conectar a SQL Server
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

// Generar la tabla HTML con solo las cabeceras
echo "<!DOCTYPE html>";
echo "<html>";
echo "<head>";
echo "'<style>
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

</style>'";
//echo "<script>
//        function mostrarDropdown(th) {
//            var dropdown = th.querySelector('.dropdown-content');
//            if (th.classList.contains('active')) {
//                dropdown.style.display = 'none';
//                th.classList.remove('active');
//            } else {
//                document.querySelectorAll('th').forEach(function(header) {
//                    header.classList.remove('active');
//                    header.querySelector('.dropdown-content').style.display = 'none';
//                });
//                dropdown.style.display = 'block';
//                th.classList.add('active');
//            }
//        }
//
//        document.addEventListener('click', function(event) {
//            var th = event.target.closest('th');
//            var dropdown = event.target.closest('.dropdown-content');
//            if (!dropdown && !th) {
//                document.querySelectorAll('th').forEach(function(header) {
//                    header.classList.remove('active');
//                    header.querySelector('.dropdown-content').style.display = 'none';
//                });
//            }
//        });
//    </script>";
echo "</head>";
echo "<body>";
echo "<table id='miTabla'>";
echo "<thead><tr>";

// Obtener los resultados
$results = array();
while($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
    $results[] = $row;
}

// Crear cabeceras de columna con los resultados
foreach ($results as $row) {
    echo "<th onclick='mostrarDropdown(this)'>";
    foreach ($row as $value) {
        echo htmlspecialchars($value) . " ";
    }
        echo "</th>";
    echo "<div class='dropdown-content'>";
    echo "<input type='radio' name='mema' value='desc' id='mayormenor'><label for='mayormenor'>Mayor a Menor</label><br>";
    echo "<input type='radio' name='mema' value='asc' id='menormayor'><label for='menormayor'>Menor a Mayor</label><br>";
    echo "<center><select name='filtro' id='filtro'>
            <option value='='>Es igual</option>
            <option value='<>' selected>No es igual</option>
            <option value='like'>Contiene</option>
            <option value='>'>Mayor a</option>
            <option value='<' >Menor a</option>
            <option value='()'>Entre</option>
        </select></center><br>";
    echo "<center><label id='campos' name='campos'>$value</label></center>";
    echo "<input type='text' id='inputId' name='inputId'><br>";
    echo "<input type='text' id='inputId2' name='inputId2'><br>";
    echo "<button onclick='miFuncion1()'>Aplicar Filtro</button><br>";
    echo "<button onclick='filtrar(0)'>Borrar Filtro</button>";
    echo "</div>";

}

echo "</tr></thead>";
echo "</table>";
echo "<script src='funciones3.js'></script>";
echo "<script src='script.js'></script>";
echo "</body>";
echo "</html>";

// Cerrar la conexión
sqlsrv_free_stmt($stmt);
sqlsrv_close($conn);
?>
