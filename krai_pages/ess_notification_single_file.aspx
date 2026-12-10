<%@ Page Language="C#" EnableSessionState="False" EnableViewState="False" %>
<%@ Import Namespace="System.Text.RegularExpressions" %>
<%@ Import Namespace="System.Collections.Generic" %>
<%@ Import Namespace="System.Configuration" %>
<%@ Import Namespace="System.Linq" %>
<%@ Import Namespace="System.Net" %>
<%@ Import Namespace="System.Net.Mail" %>
<%@ Import Namespace="System.Text" %>
<%-- ASA ESS (hr.asaindia.org) notification mails – one file, no App_Code needed.
     ESS calls: ess_notification.aspx?to_email=&to_name=&subject=&message=&link=&employee_name=&employee_code=
                &quarter=&month=&reviewer_role=&reviewer_name=&action=&remarks=&mail_type=
     Mail look is the same as before ("ASA ESS Notification", Dear …, details, link, Regards).
     Only changes: link text follows mail_type (password_reset → "Set new password"),
     password_reset mail has no detail lines, and empty lines are never shown.
     SMTP: uses the site's <system.net><mailSettings> unless EssSmtpHost is set in <appSettings>. --%>
<script runat="server">
    protected void Page_Load(object sender, EventArgs e)
    {
        EssMail.HandleAny(this);
    }

    public static class EssMail
    {
        private const string DefaultLinkBase = "https://hr.asaindia.org";
        private const string Blue = "#1d4ed8";
        private const string Green = "#15803d";
        private const string Red = "#b91c1c";
        private const string Orange = "#c2410c";
        private const string Grey = "#475569";

        // mail_type => heading, colour, button text
        private static readonly Dictionary<string, string[]> MailTypes = new Dictionary<string, string[]>
        {
            { "tour_pending",     new[] { "Tour plan waiting for your approval", Blue,   "View / Approve Tour" } },
            { "tour_forwarded",   new[] { "Your tour plan was forwarded",        Blue,   "Open ESS" } },
            { "tour_approved",    new[] { "Tour plan approved",                  Green,  "Open ESS" } },
            { "tour_returned",    new[] { "Tour plan returned for correction",   Orange, "Correct and send again" } },
            { "tour_rejected",    new[] { "Tour plan rejected",                  Red,    "Open ESS" } },
            { "tour_cancelled",   new[] { "Tour plan cancelled",                 Grey,   "Open ESS" } },
            { "tour_deleted",     new[] { "Tour plan deleted by admin",          Grey,   "Open ESS" } },
            { "tour_info",        new[] { "For your information",                Grey,   "Open ESS" } },
            { "claim_pending",    new[] { "Claim waiting for your approval",     Blue,   "View / Approve Claim" } },
            { "claim_forwarded",  new[] { "Your claim was forwarded",            Blue,   "Open ESS" } },
            { "claim_approved",   new[] { "Claim approved",                      Green,  "Open ESS" } },
            { "claim_returned",   new[] { "Claim returned for correction",       Orange, "Correct and send again" } },
            { "claim_rejected",   new[] { "Claim rejected",                      Red,    "Open ESS" } },
            { "claim_closed",     new[] { "Claim update",                        Grey,   "Open ESS" } },
            { "claim_query",      new[] { "Finance has a question on a claim",   Orange, "View / Reply" } },
            { "claim_query_info", new[] { "Finance asked about your claim",      Grey,   "Open ESS" } },
            { "claim_info",       new[] { "For your information",                Grey,   "Open ESS" } },
            { "password_reset",   new[] { "Reset your ESS password",             Blue,   "Set new password" } },
            { "claim_paid",       new[] { "Payment made for your claim",         Green,  "Open ESS" } },
            { "circular_published", new[] { "New IOM / Circular",                Blue,   "Open in ESS" } },
            { "late_claim_pending",  new[] { "Late local mileage claim – your approval", Orange, "View / Approve Request" } },
            { "late_claim_approved", new[] { "Late claim allowed",               Green,  "Fill the claim" } },
            { "late_claim_rejected", new[] { "Late claim not allowed",           Red,    "Open ESS" } }
        };

        public static void HandleAny(Page page)
        {
            string[] style;
            if (!MailTypes.TryGetValue(Param(page.Request, "mail_type"), out style))
            {
                style = new[] { "ASA ESS notification", Blue, "Open ESS" };
            }
            Handle(page, style[0], style[1], style[2]);
        }

        public static void Handle(Page page, string heading, string accentColor, string buttonText)
        {
            HttpRequest request = page.Request;
            try
            {
                if (!CallerAllowed(request)) { Answer(page, 403, false, "Caller not allowed"); return; }

                string toEmail = Param(request, "to_email");
                if (!ValidEmail(toEmail)) { Answer(page, 400, false, "to_email is missing or invalid"); return; }

                string subject = OneLine(Param(request, "subject"));
                if (subject.Length == 0) subject = "ASA ESS: " + heading;

                using (MailMessage mail = new MailMessage())
                {
                    mail.From = new MailAddress(Setting("EssMailFrom", "notification@asabhopal.org"), Setting("EssMailFromName", "ASA ESS"));
                    mail.To.Add(new MailAddress(toEmail, OneLine(Param(request, "to_name"))));
                    mail.Subject = subject;
                    mail.SubjectEncoding = Encoding.UTF8;
                    mail.BodyEncoding = Encoding.UTF8;
                    mail.IsBodyHtml = true;
                    mail.Body = BuildBody(request, heading, accentColor, buttonText);
                    using (SmtpClient smtp = BuildSmtpClient()) { smtp.Send(mail); }
                }
                Answer(page, 200, true, "Email sent");
            }
            catch (Exception error)
            {
                Answer(page, 500, false, "Email not sent: " + error.Message);
            }
        }

        // Same look as the current ESS mail: "ASA ESS Notification", Dear …, message, detail lines, link, Regards.
        // Changes: the link text follows mail_type, empty lines are left out, and the password reset mail has
        // no detail lines at all.
        private static string BuildBody(HttpRequest request, string heading, string accentColor, string buttonText)
        {
            string toName = Param(request, "to_name");
            string message = Param(request, "message");
            string link = SafeLink(Param(request, "link"));
            bool showRows = Param(request, "mail_type") != "password_reset";

            List<KeyValuePair<string, string>> rows = new List<KeyValuePair<string, string>>
            {
                new KeyValuePair<string, string>("Employee Code", Param(request, "employee_code")),
                new KeyValuePair<string, string>("Employee Name", Param(request, "employee_name")),
                new KeyValuePair<string, string>("Quarter", Param(request, "quarter")),
                new KeyValuePair<string, string>("Month", Param(request, "month")),
                new KeyValuePair<string, string>("Reviewer Role", Param(request, "reviewer_role")),
                new KeyValuePair<string, string>("Reviewer Name", Param(request, "reviewer_name")),
                new KeyValuePair<string, string>("Action", Capitalize(Param(request, "action"))),
                new KeyValuePair<string, string>("Remarks", Param(request, "remarks"))
            };

            StringBuilder html = new StringBuilder();
            html.Append("<!DOCTYPE html><html><body style=\"margin:0;padding:16px;font-family:Arial,Helvetica,sans-serif;font-size:14px;color:#111827;\">");
            html.Append("<h2 style=\"margin:0 0 20px;font-size:22px;\">ASA ESS Notification</h2>");
            html.Append("<p style=\"margin:0 0 14px;\">Dear ").Append(Enc(toName.Length > 0 ? toName : "Sir/Madam")).Append(",</p>");
            if (message.Length > 0) html.Append("<p style=\"margin:0 0 14px;\">").Append(LinkEssUrls(Enc(message))).Append("</p>");

            List<KeyValuePair<string, string>> shown = rows.Where(r => showRows && r.Value.Length > 0).ToList();
            if (shown.Count > 0)
            {
                html.Append("<table cellpadding=\"0\" cellspacing=\"0\" style=\"border-collapse:collapse;margin:0 0 20px;\">");
                foreach (KeyValuePair<string, string> row in shown)
                {
                    html.Append("<tr><td style=\"padding:3px 12px 3px 2px;\">").Append(Enc(row.Key))
                        .Append("</td><td style=\"padding:3px 2px;\">").Append(Enc(row.Value)).Append("</td></tr>");
                }
                html.Append("</table>");
            }

            if (link.Length > 0)
            {
                html.Append("<p style=\"margin:0 0 28px;\"><a href=\"").Append(Enc(link))
                    .Append("\" style=\"color:#1d4ed8;text-decoration:underline;\">").Append(Enc(buttonText)).Append("</a></p>");
            }
            html.Append("<p style=\"margin:0;\">Regards,<br><b>ASA ESS System</b></p>");
            html.Append("</body></html>");
            return html.ToString();
        }

        private static string ReviewerText(HttpRequest request)
        {
            string role = Param(request, "reviewer_role");
            string name = Param(request, "reviewer_name");
            if (name.Length == 0) return "";
            return role.Length == 0 ? name : role + " - " + name;
        }

        private static string Capitalize(string value)
        {
            return value.Length == 0 ? value : char.ToUpperInvariant(value[0]) + value.Substring(1);
        }

        private static SmtpClient BuildSmtpClient()
        {
            string host = Setting("EssSmtpHost", "");
            if (host.Length == 0) return new SmtpClient();   // <system.net><mailSettings><smtp> of web.config

            int port;
            if (!int.TryParse(Setting("EssSmtpPort", "587"), out port)) port = 587;
            SmtpClient smtp = new SmtpClient(host, port);
            smtp.DeliveryMethod = SmtpDeliveryMethod.Network;
            smtp.EnableSsl = Setting("EssSmtpEnableSsl", "true").Equals("true", StringComparison.OrdinalIgnoreCase);
            smtp.Timeout = 20000;
            string user = Setting("EssSmtpUser", "");
            if (user.Length > 0)
            {
                smtp.UseDefaultCredentials = false;
                smtp.Credentials = new NetworkCredential(user, Setting("EssSmtpPassword", ""));
            }
            return smtp;
        }

        private static bool CallerAllowed(HttpRequest request)
        {
            string allowed = Setting("EssAllowedIps", "");
            if (allowed.Length == 0) return true;
            string caller = request.UserHostAddress ?? "";
            return allowed.Split(',').Select(ip => ip.Trim()).Any(ip => ip.Length > 0 && ip == caller);
        }

        // Only links into ESS go in the mail, so the page cannot be used to send people elsewhere.
        private static string SafeLink(string link)
        {
            string linkBase = Setting("EssLinkBase", DefaultLinkBase).TrimEnd('/');
            if (link.Length == 0) return linkBase;
            if (link.Equals(linkBase, StringComparison.OrdinalIgnoreCase) ||
                link.StartsWith(linkBase + "/", StringComparison.OrdinalIgnoreCase)) return link;
            return linkBase;
        }

        private static bool ValidEmail(string email)
        {
            if (email.Length == 0 || email.Length > 254 || email.IndexOf('@') <= 0) return false;
            try { return new MailAddress(email).Address == email; }
            catch (FormatException) { return false; }
        }

        private static void Answer(Page page, int status, bool success, string message)
        {
            HttpResponse response = page.Response;
            response.Clear();
            response.StatusCode = status;
            response.ContentType = "application/json";
            response.ContentEncoding = Encoding.UTF8;
            response.Write("{\"success\":" + (success ? "true" : "false") + ",\"message\":\"" + HttpUtility.JavaScriptStringEncode(message) + "\"}");
            response.Flush();
            response.SuppressContent = true;
            HttpContext.Current.ApplicationInstance.CompleteRequest();
        }

        private static string Param(HttpRequest request, string name) { return (request.QueryString[name] ?? "").Trim(); }
        private static string OneLine(string value) { return value.Replace("\r", " ").Replace("\n", " ").Trim(); }
        private static string Enc(string value) { return HttpUtility.HtmlEncode(value ?? ""); }

        // ESS links written in the message (e.g. IOM attachment downloads) become clickable – only links into ESS.
        private static string LinkEssUrls(string encodedMessage)
        {
            string linkBase = Regex.Escape(Setting("EssLinkBase", DefaultLinkBase).TrimEnd('/'));
            return Regex.Replace(encodedMessage, linkBase + @"/[^\s<|]*",
                m => "<a href=\"" + m.Value + "\" style=\"color:#1d4ed8;\">" + m.Value + "</a>");
        }

        private static string Setting(string key, string fallback)
        {
            string value = ConfigurationManager.AppSettings[key];
            return string.IsNullOrWhiteSpace(value) ? fallback : value.Trim();
        }
    }
</script>
