<?php //
   class obtener_cabeceras extends Conectar{
   public function llenarcabeceras(){
   $conectar=parent::Conexion();
// Consultar nombres de las cabeceras
$sql = "SELECT nombre FROM cabeceras";
$result = $conectar->prepare($sql);

$cabeceras = [];
if ($result->num_rows > 0) {
    while($row = $result->fetch_assoc()) {
        $cabeceras[] = $row['nombre'];
    }
} else {
    echo "No se encontraron resultados.";
}
$conn->close();

// Devolver nombres de las cabeceras como JSON
echo json_encode($cabeceras);
   }
   }
?>

