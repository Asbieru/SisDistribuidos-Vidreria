Imports System.Collections.Generic
Imports System.Data
Imports System.Globalization

Partial Class wfReglasImportesPedido
    Inherits System.Web.UI.Page

    Private ReadOnly objPedido As New Pedido()
    Private reglas As DataTable

    Private Class BorradorRegla
        Public Maximo As String
        Public Importe As String
        Public ClaveOriginal As DataKey
    End Class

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
        Dim grilla As GridView = DirectCast(e.Item.FindControl("grvReglas"), GridView)
        EnlazarSeccion(grilla, reglas, concepto, tipo)
    End Sub

    Protected Sub rptSecciones_ItemCommand(sender As Object, e As RepeaterCommandEventArgs)
        If e.CommandName <> "AgregarRegla" Then Return
        Dim grupoAgregar As String() = Convert.ToString(e.CommandArgument).Split("|"c)
        If grupoAgregar.Length <> 2 Then Return
        Dim cambio As New CambioReglaPedido With {.Concepto = grupoAgregar(0), .Tipo = grupoAgregar(1)}
        GuardarCambio(DirectCast(e.Item.FindControl("grvReglas"), GridView), cambio,
                       DirectCast(e.Item.FindControl("txtNuevoMaximo"), TextBox),
                       DirectCast(e.Item.FindControl("txtNuevoImporte"), TextBox))
    End Sub

    Protected Sub grvReglas_RowCommand(sender As Object, e As GridViewCommandEventArgs)
        If e.CommandName <> "GuardarRegla" AndAlso e.CommandName <> "QuitarRegla" Then Return

        Dim grilla As GridView = DirectCast(sender, GridView)
        Dim indice As Integer
        If Not Integer.TryParse(Convert.ToString(e.CommandArgument), indice) OrElse
           indice < 0 OrElse indice >= grilla.Rows.Count Then Return
        Dim fila As GridViewRow = grilla.Rows(indice)
        Dim clave As DataKey = grilla.DataKeys(indice)
        Dim cambio As New CambioReglaPedido With {
            .Id = Convert.ToInt32(clave("id_regla")),
            .Version = Convert.ToBase64String(DirectCast(clave("version_fila"), Byte())),
            .Concepto = Convert.ToString(clave("concepto")),
            .Tipo = Convert.ToString(clave("tipo")),
            .Eliminar = e.CommandName = "QuitarRegla"}
        GuardarCambio(grilla, cambio, DirectCast(fila.FindControl("txtMaximo"), TextBox),
                       DirectCast(fila.FindControl("txtImporte"), TextBox))
    End Sub

    Private Sub GuardarCambio(grilla As GridView, cambio As CambioReglaPedido, maximo As TextBox, importe As TextBox)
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
        Catch ex As Exception
            If ex.Message.IndexOf("La regla cambió.", StringComparison.OrdinalIgnoreCase) >= 0 AndAlso
               ActualizarSeccion(grilla, cambio) Then
                MostrarMensaje("La regla cambió en otra sesión. Se cargaron los datos actuales de esa fila.", "mensaje-info")
            Else
                MostrarMensaje(ex.Message, "mensaje-error")
            End If
            Return
        End Try

        If cambio.Id = 0 Then
            maximo.Text = ""
            importe.Text = ""
        End If
        Dim mensaje As String = If(cambio.Eliminar, "Regla eliminada.", "Regla guardada.")
        If ActualizarSeccion(grilla, cambio) Then
            MostrarMensaje(mensaje, "mensaje-ok")
        Else
            MostrarMensaje(mensaje & " No se pudo actualizar la tabla. Recargue la página antes de volver a operar.", "mensaje-info")
        End If
    End Sub

    Private Function ActualizarSeccion(grilla As GridView, cambio As CambioReglaPedido) As Boolean
        Try
            Dim datos As DataTable = objPedido.ListarReglasImportes()
            Dim borradores As New Dictionary(Of Integer, BorradorRegla)()
            For Each fila As GridViewRow In grilla.Rows
                Dim clave As DataKey = grilla.DataKeys(fila.RowIndex)
                Dim id As Integer = Convert.ToInt32(clave("id_regla"))
                If id = cambio.Id Then Continue For

                Dim maximo As String = DirectCast(fila.FindControl("txtMaximo"), TextBox).Text
                Dim importe As String = DirectCast(fila.FindControl("txtImporte"), TextBox).Text
                If maximo = CDec(clave("maximo_material")).ToString("0.00") AndAlso
                   importe = CDec(clave("importe")).ToString("0.00") Then Continue For

                borradores.Add(id, New BorradorRegla With {.Maximo = maximo, .Importe = importe, .ClaveOriginal = clave})
            Next
            EnlazarSeccion(grilla, datos, cambio.Concepto, cambio.Tipo, borradores)
            Return True
        Catch ex As Exception
            Return False
        End Try
    End Function

    Private Sub EnlazarSeccion(grilla As GridView, datos As DataTable, concepto As String, tipo As String,
                                Optional borradores As Dictionary(Of Integer, BorradorRegla) = Nothing)
        Dim seccion As DataTable = datos
        If datos.Rows.Count > 0 Then
            seccion = New DataView(datos, "concepto = '" & concepto & "' AND tipo = '" & tipo & "'",
                                   "maximo_material", DataViewRowState.CurrentRows).ToTable()
        End If

        If borradores IsNot Nothing Then
            For Each fila As DataRow In seccion.Rows
                Dim borrador As BorradorRegla = Nothing
                If Not borradores.TryGetValue(Convert.ToInt32(fila("id_regla")), borrador) Then Continue For

                ' Conservar la versión de la edición original para detectar cambios simultáneos al guardar.
                fila("version_fila") = borrador.ClaveOriginal("version_fila")
                fila("maximo_material") = borrador.ClaveOriginal("maximo_material")
                fila("importe") = borrador.ClaveOriginal("importe")
            Next
        End If

        grilla.DataSource = seccion
        grilla.DataBind()

        If borradores Is Nothing Then Return
        For Each fila As GridViewRow In grilla.Rows
            Dim borrador As BorradorRegla = Nothing
            Dim id As Integer = Convert.ToInt32(grilla.DataKeys(fila.RowIndex)("id_regla"))
            If Not borradores.TryGetValue(id, borrador) Then Continue For
            DirectCast(fila.FindControl("txtMaximo"), TextBox).Text = borrador.Maximo
            DirectCast(fila.FindControl("txtImporte"), TextBox).Text = borrador.Importe
        Next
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
