Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization

Partial Class wfReglasImportesPedido
    Inherits System.Web.UI.Page

    Private ReadOnly objPedido As New Pedido()
    Private reglas As DataTable

    ' Claves "concepto|tipo" de las secciones que el usuario dejo ocultas.
    Private ReadOnly Property SeccionesCerradas As List(Of String)
        Get
            Dim lista As List(Of String) = TryCast(ViewState("seccionesCerradas"), List(Of String))
            If lista Is Nothing Then
                lista = New List(Of String)()
                ViewState("seccionesCerradas") = lista
            End If
            Return lista
        End Get
    End Property

    Private Shared Function ClaveSeccion(concepto As String, tipo As String) As String
        Return concepto & "|" & tipo
    End Function

    Private Function SeccionAbierta(concepto As String, tipo As String) As Boolean
        Return Not SeccionesCerradas.Contains(ClaveSeccion(concepto, tipo))
    End Function

    Protected Sub Page_Init(sender As Object, e As EventArgs) Handles Me.Init
        ViewStateUserKey = Session.SessionID
    End Sub

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        If Not IsPostBack Then CargarReglas()
    End Sub

    Private Sub CargarReglas()
        Try
            reglas = objPedido.ListarReglasImportes()
            rptSecciones.DataSource = {
                New With {.Concepto = "EXTRA", .Tipo = "ALUMINIO", .Material = "Aluminio", .Titulo = "Extras", .Primera = True},
                New With {.Concepto = "EXTRA", .Tipo = "VIDRIO", .Material = "Vidrio", .Titulo = "Extras", .Primera = False},
                New With {.Concepto = "EXTRA", .Tipo = "VENTANA", .Material = "Ventana", .Titulo = "Extras", .Primera = False},
                New With {.Concepto = "MANO_OBRA", .Tipo = "ALUMINIO", .Material = "Aluminio", .Titulo = "Mano de obra", .Primera = True},
                New With {.Concepto = "MANO_OBRA", .Tipo = "VIDRIO", .Material = "Vidrio", .Titulo = "Mano de obra", .Primera = False},
                New With {.Concepto = "MANO_OBRA", .Tipo = "VENTANA", .Material = "Ventana", .Titulo = "Mano de obra", .Primera = False}}
            rptSecciones.DataBind()
        Catch ex As Exception
            MostrarMensaje("No se pudieron cargar las reglas.", "mensaje-error")
        End Try
    End Sub

    Protected Sub rptSecciones_ItemDataBound(sender As Object, e As RepeaterItemEventArgs)
        If e.Item.DataItem Is Nothing Then Return

        Dim concepto As String = Convert.ToString(DataBinder.Eval(e.Item.DataItem, "Concepto"))
        Dim tipo As String = Convert.ToString(DataBinder.Eval(e.Item.DataItem, "Tipo"))
        Dim material As String = Convert.ToString(DataBinder.Eval(e.Item.DataItem, "Material"))
        Dim abierta As Boolean = SeccionAbierta(concepto, tipo)

        Dim enlace As LinkButton = DirectCast(e.Item.FindControl("lnkAlternar"), LinkButton)
        Dim contenido As Panel = DirectCast(e.Item.FindControl("pnlContenido"), Panel)
        enlace.Text = material & If(abierta, "  ▾", "  ▸")
        enlace.ToolTip = If(abierta, "Ocultar " & material, "Mostrar " & material)
        enlace.Attributes("aria-expanded") = If(abierta, "true", "false")
        contenido.Visible = abierta

        Dim grilla As GridView = DirectCast(e.Item.FindControl("grvReglas"), GridView)
        If reglas IsNot Nothing AndAlso reglas.Rows.Count > 0 Then
            grilla.DataSource = New DataView(reglas, "concepto = '" & concepto & "' AND tipo = '" & tipo & "'",
                                             "maximo_material", DataViewRowState.CurrentRows)
        End If
        grilla.DataBind()
    End Sub

    Protected Sub rptSecciones_ItemCommand(sender As Object, e As RepeaterCommandEventArgs)
        If e.CommandName = "AlternarSeccion" Then
            Dim grupo As String() = Convert.ToString(e.CommandArgument).Split("|"c)
            If grupo.Length = 3 Then
                Dim clave As String = ClaveSeccion(grupo(0), grupo(1))
                Dim contenido As Panel = DirectCast(e.Item.FindControl("pnlContenido"), Panel)
                Dim enlace As LinkButton = DirectCast(e.Item.FindControl("lnkAlternar"), LinkButton)
                Dim abrir As Boolean = Not contenido.Visible

                ' Se alterna en el momento, sin recargar las reglas, para no
                ' perder los importes que el usuario este escribiendo.
                If abrir Then
                    SeccionesCerradas.Remove(clave)
                Else
                    SeccionesCerradas.Add(clave)
                End If

                contenido.Visible = abrir
                enlace.Text = grupo(2) & If(abrir, "  ▾", "  ▸")
                enlace.ToolTip = If(abrir, "Ocultar " & grupo(2), "Mostrar " & grupo(2))
                enlace.Attributes("aria-expanded") = If(abrir, "true", "false")
            End If
            Return
        End If

        If e.CommandName <> "AgregarRegla" Then Return
        Dim grupoAgregar As String() = Convert.ToString(e.CommandArgument).Split("|"c)
        Dim cambio As New CambioReglaPedido With {.Concepto = grupoAgregar(0), .Tipo = grupoAgregar(1)}
        GuardarCambio(cambio, DirectCast(e.Item.FindControl("txtNuevoMaximo"), TextBox),
                       DirectCast(e.Item.FindControl("txtNuevoImporte"), TextBox))
    End Sub

    Protected Sub grvReglas_RowCommand(sender As Object, e As GridViewCommandEventArgs)
        If e.CommandName <> "GuardarRegla" AndAlso e.CommandName <> "QuitarRegla" Then Return

        Dim grilla As GridView = DirectCast(sender, GridView)
        Dim fila As GridViewRow = DirectCast(DirectCast(e.CommandSource, Control).NamingContainer, GridViewRow)
        Dim clave As DataKey = grilla.DataKeys(fila.RowIndex)
        Dim cambio As New CambioReglaPedido With {
            .Id = Convert.ToInt32(clave("id_regla")),
            .Version = Convert.ToBase64String(DirectCast(clave("version_fila"), Byte())),
            .Concepto = Convert.ToString(clave("concepto")),
            .Tipo = Convert.ToString(clave("tipo")),
            .Eliminar = e.CommandName = "QuitarRegla"}
        GuardarCambio(cambio, DirectCast(fila.FindControl("txtMaximo"), TextBox),
                       DirectCast(fila.FindControl("txtImporte"), TextBox))
    End Sub

    Private Sub GuardarCambio(cambio As CambioReglaPedido, maximo As TextBox, importe As TextBox)
        If Not cambio.Eliminar Then
            Dim maximoValor As Decimal
            Dim importeValor As Decimal
            If Not LeerImporte(maximo.Text, maximoValor) OrElse maximoValor = 0D OrElse
               Not LeerImporte(importe.Text, importeValor) Then
                MostrarMensaje("Ingrese un máximo positivo y un importe desde cero, con hasta dos decimales.", "mensaje-error")
                Return
            End If
            cambio.Maximo = maximoValor
            cambio.Importe = importeValor
        End If

        Try
            objPedido.CambiarReglaImporte(cambio)
            MostrarMensaje(If(cambio.Eliminar, "Regla eliminada.", "Regla guardada."), "mensaje-ok")
            CargarReglas()
        Catch ex As Exception
            MostrarMensaje(ex.Message, "mensaje-error")
        End Try
    End Sub

    Private Shared Function LeerImporte(texto As String, ByRef valor As Decimal) As Boolean
        Return Decimal.TryParse(texto.Trim().Replace(","c, "."c), NumberStyles.AllowDecimalPoint,
                                CultureInfo.InvariantCulture, valor) AndAlso
               valor >= 0D AndAlso valor <= 99999999.99D AndAlso Decimal.Round(valor, 2) = valor
    End Function

    Private Sub MostrarMensaje(texto As String, clase As String)
        lblMensaje.Text = Server.HtmlEncode(texto)
        lblMensaje.CssClass = clase
    End Sub
End Class
