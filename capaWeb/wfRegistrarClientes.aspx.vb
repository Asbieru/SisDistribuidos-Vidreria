Imports System.Data
Imports System.Text.RegularExpressions

Partial Class wfRegistrarClientes
    Inherits System.Web.UI.Page

    Private ReadOnly objCliente As New Cliente()

    ' Cliente que se esta editando (0 = nuevo)
    Private Property IdClienteActual As Integer
        Get
            If ViewState("idCliente") Is Nothing Then Return 0
            Return Convert.ToInt32(ViewState("idCliente"))
        End Get
        Set(value As Integer)
            ViewState("idCliente") = value
        End Set
    End Property

    ' Version leida de la BD para el control de concurrencia optimista
    Private Property VersionOriginal As Byte()
        Get
            Return TryCast(ViewState("versionCliente"), Byte())
        End Get
        Set(value As Byte())
            ViewState("versionCliente") = value
        End Set
    End Property

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        ' El acceso (sesión y permiso CLIENTES) lo valida plantilla.master.
        If Not IsPostBack Then
            CargarListado("")

            Dim id As Integer
            If Integer.TryParse(Request.QueryString("id"), id) AndAlso id > 0 Then
                CargarCliente(id)
            Else
                PrepararNuevo()
            End If
        Else
            ' Un combo deshabilitado no se envía: se reaplican RUC y largos antes del evento.
            ActualizarIdentificacion()
        End If
    End Sub

    ' ------------------------- Formulario -------------------------

    Private Sub PrepararNuevo()
        IdClienteActual = 0
        VersionOriginal = Nothing
        NuevoToken()

        lblModo.Text = "NUEVO CLIENTE"
        txtId.Text = "(automático)"
        txtNombre.Text = ""
        txtDocumento.Text = ""
        txtTelefono.Text = ""
        txtDireccion.Text = ""

        ddlTipoPersona.SelectedValue = "NATURAL"
        ddlTipoDocumento.SelectedValue = "DNI"
        btnRecargar.Visible = False
        MostrarMensaje("", "")
        ActualizarIdentificacion()
    End Sub

    Private Sub CargarCliente(id As Integer)
        If id <= 0 Then
            PrepararNuevo()
            Return
        End If

        Try
            Dim dt As DataTable = objCliente.Obtener(id)
            If dt Is Nothing OrElse dt.Rows.Count = 0 Then
                PrepararNuevo()
                MostrarMensaje("El cliente ya no existe. Actualice el listado.", "mensaje-error")
                Return
            End If

            Dim fila As DataRow = dt.Rows(0)
            IdClienteActual = id
            VersionOriginal = DirectCast(fila("version_cliente"), Byte())
            NuevoToken()

            lblModo.Text = "MODIFICAR CLIENTE"
            txtId.Text = id.ToString()
            txtNombre.Text = Texto(fila("nombre"))
            txtDocumento.Text = Texto(fila("documento"))
            ' Registros antiguos pueden traer espacios o guiones: se dejan solo los dígitos.
            txtTelefono.Text = Regex.Replace(Texto(fila("telefono")), "[^0-9]", "")
            txtDireccion.Text = Texto(fila("direccion"))

            SeleccionarTipoPersona(Texto(fila("tipo_persona")))
            SeleccionarTipoDocumento(Texto(fila("tipo_documento")))

            btnRecargar.Visible = True
            MostrarMensaje("", "")
            ActualizarIdentificacion()
        Catch ex As Exception
            MostrarMensaje(ex.Message, "mensaje-error")
        End Try
    End Sub

    Private Sub SeleccionarTipoPersona(valor As String)
        valor = If(valor, "").Trim().ToUpperInvariant()
        If valor = "NATURAL" OrElse valor = "JURIDICA" Then
            ddlTipoPersona.SelectedValue = valor
        Else
            ddlTipoPersona.SelectedIndex = -1
        End If
    End Sub

    Private Sub SeleccionarTipoDocumento(valor As String)
        valor = If(valor, "").Trim().ToUpperInvariant()
        If valor = "DNI" OrElse valor = "RUC" OrElse valor = "SIN DOCUMENTO" Then
            ddlTipoDocumento.SelectedValue = valor
        Else
            ddlTipoDocumento.SelectedIndex = -1
        End If
    End Sub

    Protected Sub ddlIdentificacion_SelectedIndexChanged(sender As Object, e As EventArgs)
        ActualizarIdentificacion()
    End Sub

    ' Ajusta etiquetas, largo del documento y texto de ayuda segun el tipo elegido.
    Private Sub ActualizarIdentificacion()
        Dim esJuridica As Boolean = ddlTipoPersona.SelectedValue = "JURIDICA"

        lblNombreCampo.Text = If(esJuridica, "Razón social * :", "Nombres y apellidos * :")

        If esJuridica Then
            ddlTipoDocumento.SelectedValue = "RUC"
        End If
        ddlTipoDocumento.Enabled = Not esJuridica

        Dim tipoDocumento As String = ddlTipoDocumento.SelectedValue
        Dim sinDocumento As Boolean = tipoDocumento = "SIN DOCUMENTO"
        txtDocumento.Enabled = Not sinDocumento
        If sinDocumento Then txtDocumento.Text = ""
        txtDocumento.MaxLength = If(tipoDocumento = "RUC", 11, 8)
        lblDocumentoCampo.Text = If(sinDocumento, "Número de documento :", "Número de documento * :")

        lblAyuda.Text = "* Obligatorio. Teléfono: 9 dígitos, opcional. " &
            If(esJuridica, "Razón social: letras, números y puntuación básica.",
                           "Nombres: solo letras y espacios.")
        Select Case tipoDocumento
            Case "DNI"
                lblAyuda.Text &= " DNI: 8 dígitos (se conservan los ceros iniciales)."
            Case "RUC"
                lblAyuda.Text &= If(esJuridica, " RUC: 11 dígitos, empieza con 20.",
                                                " RUC: 11 dígitos, empieza con 10 o 15.")
            Case "SIN DOCUMENTO"
                lblAyuda.Text &= " Sin documento: el número queda vacío."
        End Select
    End Sub

    Protected Sub btnNuevo_Click(sender As Object, e As EventArgs)
        PrepararNuevo()
        txtNombre.Focus()
    End Sub

    Protected Sub btnRecargar_Click(sender As Object, e As EventArgs)
        If IdClienteActual > 0 Then
            CargarCliente(IdClienteActual)
        End If
    End Sub

    Protected Sub btnGuardar_Click(sender As Object, e As EventArgs)
        ' ME-01: un mismo formulario solo se guarda una vez aunque llegue dos veces.
        Dim token As String = Convert.ToString(ViewState("tokenGuardado"))
        If token <> "" AndAlso token = Convert.ToString(Session("tokenClienteGuardado")) Then
            CargarListado(txtBuscar.Text)
            MostrarMensaje("Este guardado ya se procesó. Revise el listado antes de volver a intentarlo.", "mensaje-info")
            Return
        End If
        Session("tokenClienteGuardado") = token

        Try
            Dim tipoPersona As String = ddlTipoPersona.SelectedValue
            Dim tipoDocumento As String = ddlTipoDocumento.SelectedValue

            If String.IsNullOrEmpty(tipoPersona) Then
                Throw New ArgumentException("Seleccione el tipo de persona.", "tipoPersona")
            End If
            If String.IsNullOrEmpty(tipoDocumento) Then
                Throw New ArgumentException("Seleccione el tipo de documento.", "tipoDocumento")
            End If

            objCliente.ValidarDatos(txtNombre.Text, txtDocumento.Text, txtTelefono.Text,
                                    txtDireccion.Text, tipoPersona, tipoDocumento)

            Dim coincidentes As DataTable = objCliente.DocumentoCoincidente(
                txtDocumento.Text, IdClienteActual, tipoDocumento)
            If coincidentes IsNot Nothing AndAlso coincidentes.Rows.Count > 0 Then
                Throw New ArgumentException("El " & tipoDocumento & " " & txtDocumento.Text.Trim() &
                    " ya está registrado a nombre de " & coincidentes.Rows(0)("nombre").ToString() &
                    ". Búsquelo en el listado para editarlo.", "documento")
            End If

            Dim idGuardado As Integer
            If IdClienteActual = 0 Then
                idGuardado = objCliente.Insertar(txtNombre.Text, txtDocumento.Text,
                                                 txtTelefono.Text, txtDireccion.Text,
                                                 tipoPersona, tipoDocumento)
            Else
                objCliente.Actualizar(IdClienteActual, txtNombre.Text, txtDocumento.Text,
                                      txtTelefono.Text, txtDireccion.Text, VersionOriginal,
                                      tipoPersona, tipoDocumento)
                idGuardado = IdClienteActual
            End If

            Dim esNuevo As Boolean = IdClienteActual = 0
            CargarCliente(idGuardado)
            CargarListado(txtBuscar.Text)
            MostrarMensaje(If(esNuevo, "Cliente registrado correctamente: ", "Cliente actualizado correctamente: ") &
                           txtNombre.Text & ".", "mensaje-ok")
        Catch ex As Exception
            ' El token se libera para poder corregir los datos y volver a guardar.
            Session.Remove("tokenClienteGuardado")
            MostrarMensaje(ex.Message, "mensaje-error")
        End Try
    End Sub

    Private Sub NuevoToken()
        ViewState("tokenGuardado") = Guid.NewGuid().ToString("N")
    End Sub

    ' ------------------------- Listado -------------------------

    Private Sub CargarListado(filtro As String)
        Try
            Dim dt As DataTable
            If String.IsNullOrWhiteSpace(filtro) Then
                dt = objCliente.Listar()
            Else
                dt = objCliente.Buscar(filtro)
            End If

            Dim total As Integer = If(dt Is Nothing, 0, dt.Rows.Count)
            Dim totalPaginas As Integer = Math.Max(1, CInt(Math.Ceiling(total / grvClientes.PageSize)))
            If grvClientes.PageIndex >= totalPaginas Then grvClientes.PageIndex = totalPaginas - 1

            grvClientes.DataSource = dt
            grvClientes.DataBind()

            If total = 0 Then
                MostrarResumen("No se encontraron clientes.", "mensaje-info")
            Else
                Dim desde As Integer = grvClientes.PageIndex * grvClientes.PageSize + 1
                Dim hasta As Integer = Math.Min(desde + grvClientes.PageSize - 1, total)
                MostrarResumen("Mostrando " & desde & " - " & hasta & " de " & total &
                               " cliente(s). Página " & (grvClientes.PageIndex + 1) & " de " & totalPaginas & ".", "")
            End If
        Catch ex As Exception
            MostrarResumen(ex.Message, "mensaje-error")
        End Try
    End Sub

    Protected Sub btnBuscar_Click(sender As Object, e As EventArgs)
        grvClientes.PageIndex = 0   ' una búsqueda nueva empieza en la página 1
        CargarListado(txtBuscar.Text)
    End Sub

    Protected Sub btnVerTodos_Click(sender As Object, e As EventArgs)
        txtBuscar.Text = ""
        grvClientes.PageIndex = 0
        CargarListado("")
    End Sub

    Protected Sub grvClientes_PageIndexChanging(sender As Object, e As GridViewPageEventArgs)
        grvClientes.PageIndex = e.NewPageIndex
        CargarListado(txtBuscar.Text)   ' mantiene la búsqueda que estaba escrita
    End Sub

    Protected Sub grvClientes_RowCommand(sender As Object, e As GridViewCommandEventArgs)
        Dim id As Integer
        If Not Integer.TryParse(Convert.ToString(e.CommandArgument), id) OrElse id <= 0 Then Return

        If e.CommandName = "EditarCliente" Then
            CargarCliente(id)
        ElseIf e.CommandName = "EliminarCliente" Then
            EliminarCliente(id)
        End If
    End Sub

    Private Sub EliminarCliente(id As Integer)
        Try
            ' Igual que en escritorio: un cliente con pedidos conserva su historial.
            If objCliente.TienePedidos(id) Then
                MostrarMensaje("El cliente tiene pedidos y no se puede eliminar. Su historial debe conservarse.", "mensaje-info")
                Return
            End If
            objCliente.Eliminar(id)

            If IdClienteActual = id Then
                PrepararNuevo()
            End If

            CargarListado(txtBuscar.Text)
            MostrarMensaje("Cliente eliminado correctamente.", "mensaje-ok")
        Catch ex As Exception
            MostrarMensaje(ex.Message, "mensaje-error")
        End Try
    End Sub

    ' ------------------------- Utilidades -------------------------

    ' AL-14: todo texto que llega de la BD o del usuario se codifica antes de pintarlo.
    ' Solo la primera línea: oculta "Nombre del parámetro" y el detalle SQL técnico.
    Private Sub MostrarMensaje(texto As String, clase As String)
        Dim lineas As String() = If(texto, "").Split(New Char() {ControlChars.Cr, ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
        lblMensaje.CssClass = clase
        lblMensaje.Text = Server.HtmlEncode(If(lineas.Length = 0, "", lineas(0)))
    End Sub

    Private Sub MostrarResumen(texto As String, clase As String)
        lblMensajeLista.CssClass = clase
        lblMensajeLista.Text = Server.HtmlEncode(texto)
    End Sub

    Protected Function TextoTipoDocumento(valor As Object) As String
        Dim tipo As String = Texto(valor)
        Return If(tipo = "SIN DOCUMENTO", "Sin documento", tipo)
    End Function

    Private Function Texto(valor As Object) As String
        If valor Is Nothing OrElse IsDBNull(valor) Then Return ""
        Return valor.ToString()
    End Function
End Class
