Imports System.Data
Imports System.Globalization

' Kardex: movimientos del inventario (vw_inv_movimientos) por fechas y producto.
Partial Class wfVerKardex
    Inherits System.Web.UI.Page

    Private ReadOnly objInv As New Inventario()
    Private Const TODOS As String = "(Todos)"

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        ' La sesión y el permiso INVENTARIO los valida plantilla.master (Page_Init)
        ' antes de cargar la página, así que aquí no se vuelven a consultar.

        If Not IsPostBack Then
            Try
                ddlVariante.Items.Add(New ListItem(TODOS, ""))
                For Each fila As DataRow In objInv.ListarTodasLasVariantes().Rows
                    ddlVariante.Items.Add(New ListItem(fila("producto").ToString(), fila("id_variante").ToString()))
                Next
            Catch ex As Exception
                lblMensaje.Text = "No se pudieron cargar los productos."
            End Try
            txtDesde.Text = Today.AddDays(-30).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
            txtHasta.Text = Today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
            CargarKardex()
        End If
    End Sub

    Protected Sub btnBuscar_Click(sender As Object, e As EventArgs)
        grvKardex.PageIndex = 0   ' una búsqueda nueva empieza en la página 1
        CargarKardex()
    End Sub

    Protected Sub grvKardex_PageIndexChanging(sender As Object, e As GridViewPageEventArgs)
        grvKardex.PageIndex = e.NewPageIndex
        CargarKardex()   ' mantiene las fechas y el producto elegidos
    End Sub

    Private Sub CargarKardex()
        Dim desde As Date
        Dim hasta As Date
        If Not Date.TryParseExact(txtDesde.Text, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, desde) OrElse
           Not Date.TryParseExact(txtHasta.Text, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, hasta) Then
            lblMensaje.Text = "Ingrese las fechas Desde y Hasta."
            Return
        End If
        If desde > hasta Then
            lblMensaje.Text = "La fecha Desde no puede ser posterior a Hasta."
            Return
        End If

        lblMensaje.Text = ""
        Try
            Dim idVariante As Integer? = Nothing
            If ddlVariante.SelectedValue <> "" Then idVariante = CInt(ddlVariante.SelectedValue)
            ' Si "Hasta" es hoy no se pone límite superior (somee puede guardar con otra zona horaria)
            Dim limite As Date? = If(hasta >= Today, CType(Nothing, Date?), hasta)
            Dim dt As DataTable = objInv.ListarMovimientos(desde, limite, idVariante)
            Dim total As Integer = dt.Rows.Count
            Dim totalPaginas As Integer = Math.Max(1, CInt(Math.Ceiling(total / grvKardex.PageSize)))
            If grvKardex.PageIndex >= totalPaginas Then grvKardex.PageIndex = totalPaginas - 1
            grvKardex.DataSource = dt
            grvKardex.DataBind()
            If total = 0 Then
                lblResumen.Text = "Movimientos: 0"
            Else
                Dim primero As Integer = grvKardex.PageIndex * grvKardex.PageSize + 1
                Dim ultimo As Integer = Math.Min(primero + grvKardex.PageSize - 1, total)
                lblResumen.Text = "Mostrando " & primero & " - " & ultimo & " de " & total &
                                  " movimiento(s). Página " & (grvKardex.PageIndex + 1) & " de " & totalPaginas & "."
            End If
        Catch ex As Exception
            grvKardex.DataSource = Nothing
            grvKardex.DataBind()
            lblResumen.Text = ""
            lblMensaje.Text = "No se pudo cargar el kardex."
        End Try
    End Sub
End Class
