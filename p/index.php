<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<title>Tabla estilo Excel</title>
<style>
  table {
    border-collapse: collapse;
    border: 1px solid #000; /* borde externo */
    width: 100%;
  }
  th, td {
    border: 1px solid #000; /* bordes internos */
    padding: 0;
    text-align: center;
  }
  input {
    border: none; /* sin borde propio */
    width: 100%;
    height: 100%;
    box-sizing: border-box;
    padding: 4px;
  }
  input[readonly] {
    background-color: #f0f0f0; /* gris claro para no editables */
    cursor: not-allowed;
  }
</style>
</head>
<body>

<h3>Tabla estilo Excel</h3>
<table id="tabla_datos_compras">
  <thead>
    <tr>
      <th>Producto</th>
      <th>Cantidad</th>
      <th>Precio</th>
      <th>Total</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><input type="text"></td>
      <td><input type="number"></td>
      <td><input type="number"></td>
      <td><input type="text" readonly></td>
    </tr>
  </tbody>
</table>

<br>
<button onclick="agregarFila()">Agregar fila</button>

<script>
function agregarFila() {
  const tabla = document.getElementById("tabla_datos_compras").getElementsByTagName("tbody")[0];
  const fila = tabla.insertRow();

  // Configuración de columnas: editable o no
  const columnas = [
    { editable: true, type: "text" },     // Producto
    { editable: true, type: "number" },   // Cantidad
    { editable: true, type: "number" },   // Precio
    { editable: false, type: "text" }     // Total
  ];

  columnas.forEach(col => {
    const celda = fila.insertCell();
    const input = document.createElement("input");
    input.type = col.type;
    if (!col.editable) {
      input.readOnly = true;
    }
    celda.appendChild(input);
  });
}
</script>

</body>
</html>