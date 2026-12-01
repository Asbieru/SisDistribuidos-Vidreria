Imports capaNegocio
Imports System.Text.RegularExpressions

Public Class frmRegistrarClientes
    Implements IFormularioTema
    Public Property tema As String = "CLARO" Implements IFormularioTema.tema
    Public Property idCliente As Integer = 0
    Public Property idClienteGuardado As Integer = 0
    Private ReadOnly objCliente As New Cliente
    Private versionOriginal As Byte()
    Private cargando As Boolean = True
    Private datosIniciales As String()

    Private Sub frmRegistrarClientes_Load(sender As Object, e As EventArgs) Handles MyBase.Load
        AplicarTema(Me, tema)
        Dim p As Paleta = Temas.Obtener(tema)
        Panel2.BackColor = p.Fondo
        lblModo.ForeColor = p.Titulo
        idClienteGuardado = 0
        Try
            cmbTipoPersona.Items.AddRange(New Object() {"Natural", "Jurídica"})
            cmbTipoDocumento.Items.AddRange(New Object() {"DNI", "RUC", "Sin documento"})
            If idCliente = 0 Then
                lblModo.Text = "NUEVO CLIENTE"
                txtId.Text = "(automático)"
                cmbTipoPersona.SelectedIndex = 0
                cmbTipoDocumento.SelectedIndex = 0
            Else
                cargarCliente()
            End If
            btnRecargar.Visible = idCliente > 0
            cargando = False
            actualizarIdentificacion()
            datosIniciales = datosActuales()
        Catch ex As Exception
            MessageBox.Show(ex.Message, "Clientes", MessageBoxButtons.OK, MessageBoxIcon.Error)
            DialogResult = DialogResult.Cancel
        End Try
    End Sub

    Private Sub cargarCliente()
        Dim dt As DataTable = objCliente.Obtener(idCliente)
        If dt.Rows.Count = 0 Then
            MessageBox.Show("El cliente ya no existe. Actualice el listado.",
                "Clientes", MessageBoxButtons.OK, MessageBoxIcon.Warning)
            DialogResult = DialogResult.Cancel
            Return
        End If
        Dim fila As DataRow = dt.Rows(0)
        lblModo.Text = "MODIFICAR CLIENTE"
        txtId.Text = idCliente.ToString()
        txtNombre.Text = fila("nombre").ToString()
        txtDocumento.Text = fila("documento").ToString()
        ' Registros antiguos pueden traer espacios o guiones: se dejan solo los dígitos.
        txtTelefono.Text = Regex.Replace(fila("telefono").ToString(), "[^0-9]", "")
        txtDireccion.Text = fila("direccion").ToString()
        versionOriginal = DirectCast(fila("version_cliente"), Byte())
        cargando = True
        cmbTipoPersona.SelectedIndex = If(fila("tipo_persona").ToString() = "NATURAL", 0,
            If(fila("tipo_persona").ToString() = "JURIDICA", 1, -1))
        cmbTipoDocumento.SelectedIndex = -1
        cmbTipoDocumento.SelectedItem = If(fila("tipo_documento").ToString() = "SIN DOCUMENTO",
            "Sin documento", fila("tipo_documento").ToString())
        cargando = False
        actualizarIdentificacion()
        datosIniciales = datosActuales()
    End Sub

    Private Function tipoPersona() As String
        If cmbTipoPersona.SelectedIndex < 0 Then Return Nothing
        Return If(cmbTipoPersona.SelectedIndex = 0, "NATURAL", "JURIDICA")
    End Function

    Private Function tipoDocumento() As String
        If cmbTipoDocumento.SelectedIndex < 0 Then Return Nothing
        Return cmbTipoDocumento.SelectedItem.ToString().ToUpperInvariant()
    End Function

    Private Sub actualizarIdentificacion()
        If cargando Then Return
        lblNombre.Text = If(tipoPersona() = "JURIDICA", "Razón social *", "Nombres y apellidos *")
        cmbTipoDocumento.Enabled = tipoPersona() <> "JURIDICA"
        If tipoPersona() = "JURIDICA" Then cmbTipoDocumento.SelectedItem = "RUC"
        Dim sinDocumento As Boolean = tipoDocumento() = "SIN DOCUMENTO"
        txtDocumento.Enabled = Not sinDocumento
        If sinDocumento Then txtDocumento.Clear()
        txtDocumento.MaxLength = If(tipoDocumento() = "RUC", 11, 8)
        lblAyuda.Text = "* Obligatorio. Teléfono (9 dígitos) y dirección opcionales."
        If tipoPersona() Is Nothing Then
            lblAyuda.Text &= vbCrLf & "Registro anterior: seleccione persona y documento antes de guardar."
        Else
            lblAyuda.Text &= vbCrLf & If(tipoPersona() = "JURIDICA",
                "Razón social: letras, números y puntuación básica.", "Nombres: solo letras y espacios.")
            Select Case tipoDocumento()
                Case "DNI" : lblAyuda.Text &= " DNI: 8 dígitos (se conservan los ceros iniciales)."
                Case "RUC" : lblAyuda.Text &= If(tipoPersona() = "JURIDICA", " RUC: 11 dígitos, empieza con 20.",
                                                                            " RUC: 11 dígitos, empieza con 10 o 15.")
                Case "SIN DOCUMENTO" : lblAyuda.Text &= " Sin documento: el número queda vacío."
            End Select
        End If
    End Sub

    ' ---------------- Caracteres permitidos por campo ----------------
    ' KeyPress bloquea lo que se escribe y TextChanged limpia lo que se pega.
    ' Capa de negocio (Cliente.ValidarDatos) vuelve a validar al guardar.
    Private Const Letras As String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyzÁÉÍÓÚÜÑáéíóúüñ"
    Private Const PuntuacionComercial As String = ".,;:&'""()/#°º-"

    Private Function CaracterPermitido(campo As TextBox, c As Char) As Boolean
        Dim esDigito As Boolean = c >= "0"c AndAlso c <= "9"c
        If campo Is txtDocumento OrElse campo Is txtTelefono Then Return esDigito
        If c = " "c OrElse Letras.IndexOf(c) >= 0 Then Return True
        If campo Is txtNombre AndAlso tipoPersona() <> "JURIDICA" Then Return False
        Return esDigito OrElse PuntuacionComercial.IndexOf(c) >= 0
    End Function

    Private Sub campo_KeyPress(sender As Object, e As KeyPressEventArgs) Handles txtNombre.KeyPress,
        txtDocumento.KeyPress, txtTelefono.KeyPress, txtDireccion.KeyPress
        If Not Char.IsControl(e.KeyChar) AndAlso Not CaracterPermitido(DirectCast(sender, TextBox), e.KeyChar) Then
            e.Handled = True
        End If
    End Sub

    Private Sub campo_TextChanged(sender As Object, e As EventArgs) Handles txtNombre.TextChanged,
        txtDocumento.TextChanged, txtTelefono.TextChanged, txtDireccion.TextChanged
        Dim campo As TextBox = DirectCast(sender, TextBox)
        If Not campo.Focused Then Return   ' solo lo que escribe o pega el usuario
        Dim limpio As String = New String(campo.Text.Where(Function(c) CaracterPermitido(campo, c)).ToArray())
        limpio = Regex.Replace(limpio.TrimStart(), " {2,}", " ")
        If limpio = campo.Text Then Return
        Dim posicion As Integer = Math.Max(0, campo.SelectionStart - (campo.Text.Length - limpio.Length))
        campo.Text = limpio
        campo.SelectionStart = Math.Min(posicion, limpio.Length)
    End Sub

    Private Sub cmbIdentificacion_SelectedIndexChanged(sender As Object, e As EventArgs) Handles cmbTipoPersona.SelectedIndexChanged, cmbTipoDocumento.SelectedIndexChanged
        actualizarIdentificacion()
    End Sub

    Private Function datosActuales() As String()
        Return {txtNombre.Text, txtDocumento.Text, txtTelefono.Text, txtDireccion.Text,
            cmbTipoPersona.SelectedIndex.ToString(), cmbTipoDocumento.SelectedIndex.ToString()}
    End Function

    Private Function hayCambios() As Boolean
        If datosIniciales Is Nothing Then Return False
        Dim actuales As String() = datosActuales()
        For i As Integer = 0 To actuales.Length - 1
            If actuales(i) <> datosIniciales(i) Then Return True
        Next
        Return False
    End Function

    Private Sub frmRegistrarClientes_Shown(sender As Object, e As EventArgs) Handles MyBase.Shown
        txtNombre.Focus()
        txtNombre.SelectAll()
    End Sub

    Private Sub btnGuardar_Click(sender As Object, e As EventArgs) Handles btnGuardar.Click
        btnGuardar.Enabled = False
        errDatos.Clear()
        Try
            If tipoPersona() Is Nothing Then Throw New ArgumentException("Seleccione el tipo de persona.", "tipoPersona")
            objCliente.ValidarDatos(txtNombre.Text, txtDocumento.Text, txtTelefono.Text,
                txtDireccion.Text, tipoPersona(), tipoDocumento())
            Dim coincidentes As DataTable = objCliente.DocumentoCoincidente(txtDocumento.Text, idCliente, tipoDocumento())
            If coincidentes.Rows.Count > 0 Then
                Throw New ArgumentException("El " & tipoDocumento() & " " & txtDocumento.Text.Trim() &
                    " ya está registrado a nombre de " & coincidentes.Rows(0)("nombre").ToString() &
                    ". Búsquelo en el listado para editarlo.", "documento")
            End If
            Dim esNuevo As Boolean = idCliente = 0
            If idCliente = 0 Then
                idClienteGuardado = objCliente.Insertar(txtNombre.Text, txtDocumento.Text,
                                                       txtTelefono.Text, txtDireccion.Text, tipoPersona(), tipoDocumento())
            Else
                objCliente.Actualizar(idCliente, txtNombre.Text, txtDocumento.Text,
                                      txtTelefono.Text, txtDireccion.Text, versionOriginal, tipoPersona(), tipoDocumento())
                idClienteGuardado = idCliente
            End If
            MessageBox.Show(If(esNuevo, "Cliente registrado correctamente.", "Cliente actualizado correctamente."), "Clientes",
                MessageBoxButtons.OK, MessageBoxIcon.Information)
            DialogResult = DialogResult.OK
        Catch ex As ArgumentException
            Dim control As Control = txtNombre
            Select Case ex.ParamName
                Case "documento" : control = txtDocumento
                Case "telefono" : control = txtTelefono
                Case "direccion" : control = txtDireccion
                Case "tipoPersona" : control = cmbTipoPersona
                Case "tipoDocumento" : control = cmbTipoDocumento
            End Select
            Dim mensaje As String = ex.Message.Split(New String() {Environment.NewLine}, StringSplitOptions.None)(0)
            errDatos.SetError(control, mensaje)
            MessageBox.Show(mensaje, "Clientes", MessageBoxButtons.OK, MessageBoxIcon.Warning)
            control.Focus()
        Catch ex As Exception
            MessageBox.Show(ex.Message, "Clientes", MessageBoxButtons.OK, MessageBoxIcon.Error)
        Finally
            btnGuardar.Enabled = True
        End Try
    End Sub

    Private Sub btnRecargar_Click(sender As Object, e As EventArgs) Handles btnRecargar.Click
        If MessageBox.Show("Se reemplazarán los datos de la pantalla por los últimos datos guardados. ¿Continuar?",
            "Recargar cliente", MessageBoxButtons.YesNo, MessageBoxIcon.Question,
            MessageBoxDefaultButton.Button2) <> DialogResult.Yes Then Return
        Try
            cargarCliente()
            errDatos.Clear()
        Catch ex As Exception
            MessageBox.Show(ex.Message, "Clientes", MessageBoxButtons.OK, MessageBoxIcon.Error)
        End Try
    End Sub

    Private Sub btnCancelar_Click(sender As Object, e As EventArgs) Handles btnCancelar.Click
        Close()
    End Sub

    Private Sub frmRegistrarClientes_FormClosing(sender As Object, e As FormClosingEventArgs) Handles MyBase.FormClosing
        If DialogResult = DialogResult.OK OrElse Not hayCambios() Then Return
        If MessageBox.Show("Hay cambios sin guardar. ¿Desea descartarlos?", "Clientes",
            MessageBoxButtons.YesNo, MessageBoxIcon.Question,
            MessageBoxDefaultButton.Button2) <> DialogResult.Yes Then
            e.Cancel = True
            DialogResult = DialogResult.None
        End If
    End Sub
End Class
