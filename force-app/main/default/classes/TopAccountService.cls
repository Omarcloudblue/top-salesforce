public without sharing class TopAccountService {

    private static final String API_URL = 'https://squatter-saved-broiler.ngrok-free.dev';
    private static final String API_KEY  = 'top-sf-secret-key-2024';

    public class AccountResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String  message;
        @AuraEnabled public String  maskedEmail;
        @AuraEnabled public String  recordId;
    }

    // ── Registro ──────────────────────────────────────────────────────────────

    @AuraEnabled
    public static AccountResult createAccount(String username, String password, String email) {
        AccountResult result = new AccountResult();
        try {
            HttpResponse res = doPost('/create-account',
                new Map<String, String>{ 'username' => username, 'password' => password, 'email' => email });

            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            result.success = (Boolean) body.get('success');
            result.message = (String)  body.get('message');

            if (result.success) {
                sendWelcomeEmail(username, email);
                result.recordId = createGameAccountRecord(username, email);
            }
        } catch (Exception e) {
            result.success = false;
            result.message = 'Error al conectar con el servidor: ' + e.getMessage();
        }
        return result;
    }

    private static String createGameAccountRecord(String username, String email) {
        try {
            Top_Account__c record = new Top_Account__c(
                Name              = username,
                Username__c       = username,
                Email__c          = email,
                Game_Server__c    = 'Tales of Pirates — Shard 1',
                DB_Server__c      = 'OMARMOLEJO1997 / AccountServer',
                Registration_Date__c = System.now(),
                Status__c         = 'Active'
            );
            insert record;
            return record.Id;
        } catch (Exception e) {
            System.debug('Error creando registro Top_Account__c: ' + e.getMessage());
            return null;
        }
    }

    // ── Forgot Password — Paso 1: solicitar OTP ───────────────────────────────

    @AuraEnabled
    public static AccountResult requestOtp(String username) {
        AccountResult result = new AccountResult();
        try {
            HttpResponse res = doPost('/request-otp',
                new Map<String, String>{ 'username' => username });

            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            result.success = (Boolean) body.get('success');
            result.message = (String)  body.get('message');

            if (result.success) {
                String otp       = (String) body.get('otp');
                String fullEmail = (String) body.get('fullEmail');
                result.maskedEmail = (String) body.get('email');
                sendOtpEmail(username, fullEmail, otp);
            }
        } catch (Exception e) {
            result.success = false;
            result.message = 'Error al conectar con el servidor: ' + e.getMessage();
        }
        return result;
    }

    // ── Forgot Password — Paso 2: verificar OTP ───────────────────────────────

    @AuraEnabled
    public static AccountResult verifyOtp(String username, String otp) {
        AccountResult result = new AccountResult();
        try {
            HttpResponse res = doPost('/verify-otp',
                new Map<String, String>{ 'username' => username, 'otp' => otp });

            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            result.success = (Boolean) body.get('success');
            result.message = (String)  body.get('message');
        } catch (Exception e) {
            result.success = false;
            result.message = 'Error al conectar con el servidor: ' + e.getMessage();
        }
        return result;
    }

    // ── Forgot Password — Paso 3: nueva contraseña ────────────────────────────

    @AuraEnabled
    public static AccountResult resetPassword(String username, String otp, String newPassword) {
        AccountResult result = new AccountResult();
        try {
            HttpResponse res = doPost('/reset-password',
                new Map<String, String>{ 'username' => username, 'otp' => otp, 'newPassword' => newPassword });

            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            result.success = (Boolean) body.get('success');
            result.message = (String)  body.get('message');
        } catch (Exception e) {
            result.success = false;
            result.message = 'Error al conectar con el servidor: ' + e.getMessage();
        }
        return result;
    }

    // ── Stats ─────────────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static Integer getAccountCount() {
        return [SELECT COUNT() FROM Top_Account__c];
    }

    // ── HTTP helper ───────────────────────────────────────────────────────────

    private static HttpResponse doPost(String path, Map<String, String> bodyMap) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(API_URL + path);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('x-api-key', API_KEY);
        req.setHeader('ngrok-skip-browser-warning', 'true');
        req.setTimeout(10000);
        req.setBody(JSON.serialize(bodyMap));
        return new Http().send(req);
    }

    // ── Emails ────────────────────────────────────────────────────────────────

    private static void sendWelcomeEmail(String username, String toEmail) {
        try {
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{ toEmail });
            email.setSubject('⚓ ¡Bienvenido a Tales of Pirates, ' + username + '!');
            email.setHtmlBody(buildWelcomeEmailHtml(username));
            email.setSaveAsActivity(false);
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        } catch (Exception e) {
            System.debug('Error enviando email de bienvenida: ' + e.getMessage());
        }
    }

    private static void sendOtpEmail(String username, String toEmail, String otp) {
        try {
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{ toEmail });
            email.setSubject('⚓ Tu código de verificación — Tales of Pirates');
            email.setHtmlBody(buildOtpEmailHtml(username, otp));
            email.setSaveAsActivity(false);
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        } catch (Exception e) {
            System.debug('Error enviando email OTP: ' + e.getMessage());
        }
    }

    // ── Templates HTML ────────────────────────────────────────────────────────

    private static String buildWelcomeEmailHtml(String username) {
        return '<!DOCTYPE html><html lang="es"><head><meta charset="UTF-8">' +
        '<title>Bienvenido a Tales of Pirates</title></head>' +
        '<body style="margin:0;padding:0;background-color:#0a0e1a;font-family:Georgia,serif;">' +
        '<table width="100%" cellpadding="0" cellspacing="0" style="background-color:#0a0e1a;padding:40px 0;">' +
        '<tr><td align="center">' +
        '<table width="600" cellpadding="0" cellspacing="0" style="background:linear-gradient(180deg,#0d1f3c 0%,#0a0e1a 100%);border:2px solid #c9a84c;border-radius:8px;overflow:hidden;">' +
        '<tr><td style="background:linear-gradient(180deg,#0a1628 0%,#0d2244 100%);padding:24px;text-align:center;">' +
        '<div style="font-size:64px;line-height:1;">&#9875;</div>' +
        '<div style="font-size:28px;color:#c9a84c;font-weight:bold;letter-spacing:4px;text-shadow:0 0 20px rgba(201,168,76,0.5);">TALES OF PIRATES</div>' +
        '<div style="color:#7aa3c8;font-size:12px;letter-spacing:5px;margin-top:4px;">THE HIGH SEAS AWAIT</div>' +
        '<div style="height:2px;background:linear-gradient(90deg,transparent,#c9a84c,transparent);margin-top:16px;"></div>' +
        '</td></tr>' +
        '<tr><td style="padding:32px 40px;color:#d4c5a9;">' +
        '<p style="font-size:16px;color:#c9a84c;margin:0 0 16px 0;">&#9888; Aviso del Capitán</p>' +
        '<p style="font-size:14px;line-height:1.7;margin:0 0 12px 0;">Marinero <strong style="color:#ffffff;">' + username + '</strong>,</p>' +
        '<p style="font-size:14px;line-height:1.7;margin:0 0 24px 0;">Tu registro en los mares de <strong style="color:#c9a84c;">Tales of Pirates</strong> ha sido completado. Las aguas te esperan, cargadas de tesoros, batallas y gloria.</p>' +
        '<div style="background:rgba(201,168,76,0.08);border:1px solid #c9a84c;border-radius:4px;padding:18px 22px;margin:0 0 22px 0;">' +
        '<p style="color:#c9a84c;font-size:12px;letter-spacing:3px;margin:0 0 12px 0;">&#9875; CREDENCIALES DE ACCESO</p>' +
        '<table width="100%" cellpadding="5" cellspacing="0">' +
        '<tr><td style="color:#7aa3c8;font-size:12px;width:100px;">Usuario</td><td style="color:#ffffff;font-size:14px;font-weight:bold;">' + username + '</td></tr>' +
        '<tr><td style="color:#7aa3c8;font-size:12px;">Servidor</td><td style="color:#ffffff;font-size:12px;">Tales of Pirates — Shard 1</td></tr>' +
        '</table></div>' +
        '<p style="font-size:12px;color:#6b7a8d;line-height:1.6;margin:0;">&#9888; Nunca compartas tu contraseña. El equipo de <strong>Tales of Pirates</strong> jamás te la solicitará.</p>' +
        '</td></tr>' +
        '<tr><td style="background:#060a14;padding:16px 40px;text-align:center;border-top:1px solid #1e2d45;">' +
        '<p style="color:#3d4f63;font-size:11px;margin:0;">&#9875; &nbsp; Tales of Pirates &nbsp; &#9875;</p>' +
        '</td></tr></table></td></tr></table></body></html>';
    }

    private static String buildOtpEmailHtml(String username, String otp) {
        return '<!DOCTYPE html><html lang="es"><head><meta charset="UTF-8">' +
        '<title>Código de verificación — Tales of Pirates</title></head>' +
        '<body style="margin:0;padding:0;background-color:#0a0e1a;font-family:Georgia,serif;">' +
        '<table width="100%" cellpadding="0" cellspacing="0" style="background-color:#0a0e1a;padding:40px 0;">' +
        '<tr><td align="center">' +
        '<table width="600" cellpadding="0" cellspacing="0" style="background:linear-gradient(180deg,#0d1f3c 0%,#0a0e1a 100%);border:2px solid #c9a84c;border-radius:8px;overflow:hidden;">' +
        '<tr><td style="background:linear-gradient(180deg,#0a1628 0%,#0d2244 100%);padding:24px;text-align:center;">' +
        '<div style="font-size:56px;line-height:1;">&#128273;</div>' +
        '<div style="font-size:24px;color:#c9a84c;font-weight:bold;letter-spacing:4px;margin-top:8px;">CÓDIGO DE VERIFICACIÓN</div>' +
        '<div style="color:#7aa3c8;font-size:12px;letter-spacing:4px;margin-top:4px;">TALES OF PIRATES</div>' +
        '<div style="height:2px;background:linear-gradient(90deg,transparent,#c9a84c,transparent);margin-top:16px;"></div>' +
        '</td></tr>' +
        '<tr><td style="padding:32px 40px;color:#d4c5a9;text-align:center;">' +
        '<p style="font-size:14px;color:#8aaccc;margin:0 0 8px 0;">Marinero <strong style="color:#ffffff;">' + username + '</strong>, recibiste este mensaje porque solicitaste recuperar tu contraseña.</p>' +
        '<p style="font-size:13px;color:#6b7a8d;margin:0 0 28px 0;">Ingresa el siguiente código en el formulario. <strong style="color:#e07070;">Expira en 5 minutos.</strong></p>' +
        '<div style="background:rgba(201,168,76,0.06);border:2px solid #c9a84c;border-radius:6px;padding:28px 20px;margin:0 0 28px 0;display:inline-block;width:100%;box-sizing:border-box;">' +
        '<p style="color:#7aa3c8;font-size:11px;letter-spacing:4px;margin:0 0 12px 0;">TU CÓDIGO OTP</p>' +
        '<div style="font-size:42px;font-weight:bold;color:#c9a84c;letter-spacing:14px;text-shadow:0 0 20px rgba(201,168,76,0.4);">' + otp + '</div>' +
        '</div>' +
        '<p style="font-size:12px;color:#6b7a8d;line-height:1.6;margin:0;">&#9888; Si no solicitaste este código, ignora este mensaje. Tu contraseña no será cambiada.</p>' +
        '</td></tr>' +
        '<tr><td style="background:#060a14;padding:16px 40px;text-align:center;border-top:1px solid #1e2d45;">' +
        '<p style="color:#3d4f63;font-size:11px;margin:0;">&#9875; &nbsp; Tales of Pirates &nbsp; &#9875;</p>' +
        '</td></tr></table></td></tr></table></body></html>';
    }
}
