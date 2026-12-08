<?php
header('Content-Type: application/json');

// Conexión a SQL Server
$serverName = "localhost";
$connectionOptions = array(
    "Database" => "Veterinaria",
    "Uid" => "sa",
    "PWD" => "16993845"
);

$conn = sqlsrv_connect($serverName, $connectionOptions);

if ($conn === false) {
    die(json_encode(["error" => sqlsrv_errors()]));
}

// Consulta para obtener todos los menús
$sql = "SELECT id_menu, nombre_menu, url_menu, icono_menu, orden_menu, id_padre 
        FROM menu 
        ORDER BY id_padre, orden_menu";
$stmt = sqlsrv_query($conn, $sql);

if ($stmt === false) {
    die(json_encode(["error" => sqlsrv_errors()]));
}

// Almacenar los resultados en un array asociativo
$menuItems = [];
while ($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
    $menuItems[] = $row;
}

// Función para construir el menú jerárquico
function buildMenu($items, $parentId = null) {
    $menu = [];
    foreach ($items as $item) {
        if ($item['id_padre'] == $parentId) {
            $item['submenus'] = buildMenu($items, $item['id_menu']);
            $menu[] = $item;
        }
    }
    return $menu;
}

// Construir el menú jerárquico
$menuHierarchy = buildMenu($menuItems);

// Devolver el menú en formato JSON
echo json_encode($menuHierarchy);

sqlsrv_free_stmt($stmt);
sqlsrv_close($conn);
?>

