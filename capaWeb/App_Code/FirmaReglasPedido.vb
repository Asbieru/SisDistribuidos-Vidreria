Imports System.Configuration
Imports System.Globalization
Imports System.Security.Cryptography
Imports System.Text

Public Class CambioReglaPedido
    Public Property Id As Integer
    Public Property Version As String
    Public Property Concepto As String
    Public Property Tipo As String
    Public Property Maximo As Decimal
    Public Property Importe As Decimal
    Public Property Eliminar As Boolean
End Class

Public NotInheritable Class FirmaReglasPedido
    Private Sub New()
    End Sub

    Public Shared Function Firmar(contenido As String, fecha As Long) As String
        Dim clave As String = Environment.GetEnvironmentVariable("CLAVE_REGLAS_PEDIDO")
        If String.IsNullOrWhiteSpace(clave) Then clave = ConfigurationManager.AppSettings("ClaveReglasPedido")
        If String.IsNullOrWhiteSpace(clave) OrElse clave.Length < 32 Then
            Throw New InvalidOperationException("Falta configurar la clave del servicio para guardar las recomendaciones.")
        End If
        Using hmac As New HMACSHA256(Encoding.UTF8.GetBytes(clave))
            Dim datos As String = fecha.ToString(CultureInfo.InvariantCulture) & vbLf & contenido
            Return Convert.ToBase64String(hmac.ComputeHash(Encoding.UTF8.GetBytes(datos)))
        End Using
    End Function

    Public Shared Function Validar(contenido As String, fecha As Long, firma As String) As Boolean
        Dim ahora As Long = DateTimeOffset.UtcNow.ToUnixTimeSeconds()
        If fecha < ahora - 120 OrElse fecha > ahora + 120 OrElse contenido Is Nothing OrElse firma Is Nothing Then Return False
        Dim esperada As String = Firmar(contenido, fecha)
        If firma.Length <> esperada.Length Then Return False

        Dim diferencia As Integer = 0
        For i As Integer = 0 To esperada.Length - 1
            diferencia = diferencia Or (AscW(firma(i)) Xor AscW(esperada(i)))
        Next
        Return diferencia = 0
    End Function
End Class
