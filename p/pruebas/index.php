<!DOCTYPE html>
<html>
<head>
    <title>Dropdown en Tabla</title>
    <style>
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
    </style>
</head>
<body>

    <table id="miTabla">
        <thead>
            <tr>
                <th onclick="mostrarDropdown(this)">Columna 1</th>
                <th onclick="mostrarDropdown(this)">Columna 2</th>
            </tr>
        </thead>
    </table>

    <div id="dropdown" class="dropdown-content">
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
    </div>

    <script src="script.js"></script>
</body>
</html>
