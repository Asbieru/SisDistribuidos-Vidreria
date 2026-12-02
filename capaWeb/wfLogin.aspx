<%@ Page Language="VB" AutoEventWireup="false" CodeFile="wfLogin.aspx.vb" Inherits="wfLogin" %>

<!DOCTYPE html>

<html>
<head runat="server">
    <meta http-equiv="Content-Type" content="text/html; charset=utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Iniciar sesión - Vidriería Percy</title>
    <link rel="icon" href="recursos/favicon.ico" type="image/x-icon" />
    <link href="recursos/estilos/sistema.css" rel="stylesheet" type="text/css" />
    <script src="https://www.google.com/recaptcha/api.js?render=<%= RecaptchaSiteKey %>" type="text/javascript"></script>
    <style type="text/css">
        /* Fondo negro propio del acceso, por si la hoja de estilos externa
           no se carga o la imagen de fondo no esta disponible. */
        html,
        body,
        body.pagina-acceso {
            background: #000000 !important;
            color: #ffffff;
        }

        .pagina-acceso [data-bloqueo-login] {
            cursor: not-allowed;
            opacity: 0.6;
        }
    </style>
</head>
<body class="tema-oscuro pagina-acceso">
    <form id="form1" runat="server">
        <div class="acceso-contenedor">
            <table class="tabla-acceso" cellpadding="0" cellspacing="0">
                <tr>
                    <td class="acceso-logo">
                        <img src="recursos/logo.png" alt="Vidriería Percy" />
                    </td>
                </tr>
                <tr>
                    <td class="acceso-titulo">INICIO DE SESIÓN</td>
                </tr>
                <tr>
                    <td class="acceso-subtitulo">Ingrese su usuario y contraseña para continuar</td>
                </tr>
                <tr>
                    <td class="acceso-panel">
                        <table class="tabla-campos-acceso" cellpadding="0" cellspacing="0">
                            <tr>
                                <td class="acceso-etiqueta">Usuario :</td>
                                <td>
                                    <asp:TextBox ID="txtUsuario" runat="server" CssClass="campo"
                                        MaxLength="100" autocomplete="username"></asp:TextBox>
                                </td>
                            </tr>
                            <tr>
                                <td class="acceso-etiqueta">Contraseña :</td>
                                <td>
                                    <asp:TextBox ID="txtContrasena" runat="server" CssClass="campo"
                                        TextMode="Password" MaxLength="100" autocomplete="current-password"></asp:TextBox>
                                </td>
                            </tr>
                            <tr>
                                <td colspan="2" class="acceso-check">
                                    <asp:CheckBox ID="chbCambiar" runat="server" AutoPostBack="True"
                                        OnCheckedChanged="chbCambiar_CheckedChanged"
                                        Text="Cambiar Contraseña" />
                                </td>
                            </tr>
                        </table>

                        <asp:Panel ID="pnlCambio" runat="server" Visible="False">
                            <table class="tabla-campos-acceso" cellpadding="0" cellspacing="0">
                                <tr>
                                    <td class="acceso-etiqueta">Pregunta :</td>
                                    <td>
                                        <asp:TextBox ID="txtPregunta" runat="server" CssClass="campo"
                                            ReadOnly="True"></asp:TextBox>
                                    </td>
                                </tr>
                                <tr>
                                    <td class="acceso-etiqueta">Respuesta :</td>
                                    <td>
                                        <asp:TextBox ID="txtRespuesta" runat="server" CssClass="campo"
                                            MaxLength="200"></asp:TextBox>
                                    </td>
                                </tr>
                                <tr>
                                    <td colspan="2" class="acceso-acciones">
                                        <asp:Button ID="btnCambiar" runat="server" CssClass="boton boton-primario"
                                            Text="Cambiar Contraseña" OnClick="btnCambiar_Click" />
                                    </td>
                                </tr>
                            </table>
                        </asp:Panel>

                        <asp:HiddenField ID="hfRecaptchaToken" runat="server" />

                        <div class="acceso-acciones">
                            <asp:Button ID="btnIngresar" runat="server" CssClass="boton boton-primario"
                                Text="Ingresar" OnClick="btnIngresar_Click"
                                OnClientClick="return ejecutarRecaptcha();" UseSubmitBehavior="false" />
                        </div>
                    </td>
                </tr>
                <tr>
                    <td class="acceso-mensaje">
                        <asp:Label ID="lblMensaje" runat="server"></asp:Label>
                        <asp:Label ID="lblBloqueoLogin" runat="server" CssClass="mensaje-info" role="status" />
                    </td>
                </tr>
                <tr>
                    <td class="acceso-pie">© 2026 Todos los derechos reservados USAT</td>
                </tr>
            </table>
        </div>

        <script type="text/javascript">
        (function () {
            var aviso = document.getElementById('<%= lblBloqueoLogin.ClientID %>');
            var boton = document.getElementById('<%= btnIngresar.ClientID %>');
            var desbloquearEn = aviso ? Date.now() + Number(aviso.getAttribute('data-segundos')) * 1000 : 0;

            if (aviso) {
                var controles = document.querySelectorAll('[data-bloqueo-login]');
                var ultimoSegundo = null;
                var reloj = window.setInterval(function () {
                    var segundos = Math.max(0, Math.ceil((desbloquearEn - Date.now()) / 1000));
                    if (segundos === ultimoSegundo) return;
                    ultimoSegundo = segundos;

                    if (segundos > 0) {
                        aviso.textContent = 'Inicio de sesión bloqueado. Podrá volver a intentar en ' +
                            (segundos === 1 ? '1 segundo.' : segundos + ' segundos.');
                        return;
                    }

                    window.clearInterval(reloj);
                    for (var i = 0; i < controles.length; i++) {
                        controles[i].disabled = false;
                        controles[i].removeAttribute('data-bloqueo-login');
                    }
                    aviso.textContent = 'Ya puede volver a intentar iniciar sesión.';
                }, 250);
            }

            window.ejecutarRecaptcha = function () {
                if (Date.now() < desbloquearEn || boton.disabled || window.__recaptchaEnviando) return false;
                window.__recaptchaEnviando = true;

                var oculto = document.getElementById('<%= hfRecaptchaToken.ClientID %>');
                if (oculto) oculto.value = '';

                function enviar() {
                    if (typeof __doPostBack === 'function') {
                        __doPostBack('<%= btnIngresar.UniqueID %>', '');
                    } else {
                        document.forms[0].submit();
                    }
                }

                if (typeof grecaptcha === 'undefined' || typeof grecaptcha.execute !== 'function') {
                    enviar();
                    return false;
                }

                grecaptcha.ready(function () {
                    grecaptcha.execute('<%= RecaptchaSiteKey %>', { action: 'login' })
                        .then(function (token) {
                            if (oculto) oculto.value = token;
                            enviar();
                        })
                        .catch(function () { enviar(); });
                });

                return false;
            };
        })();
        </script>
    </form>
</body>
</html>
