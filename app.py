from flask import Flask, redirect, request, render_template, url_for
import mysql.connector

app = Flask(__name__)



#  CONEXIÓN Y HELPER


def conectar():
    return mysql.connector.connect(
        host="localhost",
        user="root",
        password="",
        database="tienda_clientes"
    )

def llamar_procedure(nombre, params=()):
    conexion  = None
    cursor    = None
    resultados = []
    try:
        conexion = conectar()
        cursor   = conexion.cursor()
        cursor.callproc(nombre, params)
        conexion.commit()
        for result in cursor.stored_results():
            resultados = result.fetchall()
    except Exception as e:
        print(f"Error en procedure '{nombre}': {e}")
    finally:
        if cursor:
            cursor.close()
        if conexion and conexion.is_connected():
            conexion.close()
    return resultados


# ============================================================
#  INICIO
# ============================================================

@app.route('/')
@app.route('/welcome')
def welcome():
    return render_template('welcome.html')

@app.route('/dashboard')
def index():
    return render_template('index.html')


# ============================================================
#  CLIENTES
# ============================================================

@app.route('/clientes')
def clientes():
    datos = llamar_procedure('sp_listar_clientes')
    return render_template('clientes.html', clientes=datos)

@app.route('/clientes/agregar', methods=['POST'])
def agregar_cliente():
    try:
        cedula    = request.form['cedula']
        nombre    = request.form['nombre']
        telefono  = request.form['telefono']
        correo    = request.form['correo']
        direccion = request.form['direccion']
        llamar_procedure('sp_insertar_cliente', (cedula, nombre, telefono, correo, direccion))
        return redirect(url_for('clientes'))
    except Exception as e:
        return f"Error al agregar cliente: {e}"

@app.route('/clientes/eliminar/<int:id>')
def eliminar_cliente(id):
    try:
        llamar_procedure('sp_eliminar_cliente', (id,))
        return redirect(url_for('clientes'))
    except Exception as e:
        return f"Error al eliminar cliente: {e}"


# ============================================================
#  PRODUCTOS
# ============================================================

@app.route('/productos')
def productos():
    datos = llamar_procedure('sp_listar_productos')
    return render_template('productos.html', productos=datos)

@app.route('/productos/agregar', methods=['POST'])
def agregar_producto():
    try:
        nombre = request.form['nombre']
        precio = float(request.form['precio'])
        llamar_procedure('sp_insertar_producto', (nombre, precio))
        return redirect(url_for('productos'))
    except Exception as e:
        return f"Error al agregar producto: {e}"

@app.route('/productos/eliminar/<int:id>')
def eliminar_producto(id):
    try:
        llamar_procedure('sp_eliminar_producto', (id,))
        return redirect(url_for('productos'))
    except Exception as e:
        return f"Error al eliminar producto: {e}"


# ============================================================
#  FACTURAS
# ============================================================

@app.route('/facturas')
def facturas():
    datos    = llamar_procedure('sp_listar_facturas')
    clientes = llamar_procedure('sp_listar_clientes')
    return render_template('facturas.html', facturas=datos, clientes=clientes)

@app.route('/facturas/agregar', methods=['POST'])
def agregar_factura():
    try:
        id_cliente = int(request.form['id_cliente'])
        resultado  = llamar_procedure('sp_insertar_factura', (id_cliente,))
        # El procedure retorna el id de la nueva factura
        id_factura = resultado[0][0] if resultado else None
        if id_factura:
            return redirect(url_for('detalle_factura', id=id_factura))
        return redirect(url_for('facturas'))
    except Exception as e:
        return f"Error al agregar factura: {e}"

@app.route('/facturas/eliminar/<int:id>')
def eliminar_factura(id):
    try:
        llamar_procedure('sp_eliminar_factura', (id,))
        return redirect(url_for('facturas'))
    except Exception as e:
        return f"Error al eliminar factura: {e}"


# ============================================================
#  DETALLE DE FACTURA
# ============================================================

@app.route('/facturas/<int:id>/detalle')
def detalle_factura(id):
    detalle   = llamar_procedure('sp_listar_detalle_factura', (id,))
    productos = llamar_procedure('sp_listar_productos')
    facturas  = llamar_procedure('sp_listar_facturas')
    factura_actual = next((f for f in facturas if f[0] == id), None)
    return render_template('detalle_factura.html',
                           detalle=detalle,
                           productos=productos,
                           factura=factura_actual,
                           id_factura=id)

@app.route('/facturas/<int:id>/detalle/agregar', methods=['POST'])
def agregar_detalle(id):
    try:
        id_producto = int(request.form['id_producto'])
        cantidad    = int(request.form['cantidad'])
        llamar_procedure('sp_agregar_detalle_factura', (id, id_producto, cantidad))
        return redirect(url_for('detalle_factura', id=id))
    except Exception as e:
        return f"Error al agregar producto a factura: {e}"

@app.route('/facturas/<int:id_factura>/detalle/eliminar/<int:id_detalle>')
def eliminar_detalle(id_factura, id_detalle):
    try:
        llamar_procedure('sp_eliminar_detalle_factura', (id_detalle, id_factura))
        return redirect(url_for('detalle_factura', id=id_factura))
    except Exception as e:
        return f"Error al eliminar producto de factura: {e}"



#  CATEGORÍAS

@app.route('/categorias')
def categorias():
    datos = llamar_procedure('sp_listar_categorias')
    return render_template('categorias.html', categorias=datos)

# buscar cliente por cédula (o mostrar todos si no se ingresa nada)

@app.route('/clientes/buscar', methods=['GET'])
def buscar_cliente():
    cedula = request.args.get('cedula', '').strip()
    if cedula:
        datos = llamar_procedure('sp_buscar_cliente_cedula', (cedula,))
    else:
        datos = llamar_procedure('sp_listar_clientes')
    return render_template('clientes.html', clientes=datos)


# ============================================================

if __name__ == '__main__':
    app.run(debug=True)