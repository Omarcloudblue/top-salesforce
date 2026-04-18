import { LightningElement, track } from 'lwc';
import createAccount from '@salesforce/apex/TopAccountService.createAccount';
import requestOtp    from '@salesforce/apex/TopAccountService.requestOtp';
import verifyOtp     from '@salesforce/apex/TopAccountService.verifyOtp';
import resetPassword from '@salesforce/apex/TopAccountService.resetPassword';
import topChar from '@salesforce/resourceUrl/top_char';
import topLogo from '@salesforce/resourceUrl/top_logo';

// Vistas posibles: 'register' | 'forgot-step1' | 'forgot-step2' | 'forgot-step3' | 'forgot-success'
const VIEW_REGISTER       = 'register';
const VIEW_FORGOT_STEP1   = 'forgot-step1';
const VIEW_FORGOT_STEP2   = 'forgot-step2';
const VIEW_FORGOT_STEP3   = 'forgot-step3';
const VIEW_FORGOT_SUCCESS = 'forgot-success';

export default class TopAccountCreator extends LightningElement {

    // ── Recursos estáticos ────────────────────────────────────────────────────
    topCharUrl = topChar;
    topLogoUrl = topLogo;

    // ── Estado general ────────────────────────────────────────────────────────
    @track view = VIEW_REGISTER;
    @track isLoading = false;
    @track errorMessage = '';

    // ── Registro ──────────────────────────────────────────────────────────────
    @track username = '';
    @track password = '';
    @track email = '';
    @track successMessage = '';
    @track createdUsername = '';

    // ── Forgot Password ───────────────────────────────────────────────────────
    @track forgotUsername  = '';
    @track forgotOtp       = '';
    @track forgotMaskedEmail = '';
    @track newPassword     = '';
    @track confirmPassword = '';

    // ── Getters de vista ──────────────────────────────────────────────────────
    get isViewRegister()      { return this.view === VIEW_REGISTER; }
    get isViewForgotStep1()   { return this.view === VIEW_FORGOT_STEP1; }
    get isViewForgotStep2()   { return this.view === VIEW_FORGOT_STEP2; }
    get isViewForgotStep3()   { return this.view === VIEW_FORGOT_STEP3; }
    get isViewForgotSuccess() { return this.view === VIEW_FORGOT_SUCCESS; }

    get isNotLoading() { return !this.isLoading; }

    get showForm() {
        return !this.isLoading && !this.successMessage && this.isViewRegister;
    }

    // ── Getters de disabled ───────────────────────────────────────────────────
    get isSubmitDisabled()       { return !this.username || !this.password || !this.email; }
    get isForgotStep1Disabled()  { return !this.forgotUsername.trim(); }
    get isForgotStep2Disabled()  { return this.forgotOtp.trim().length !== 6; }
    get isForgotStep3Disabled()  { return !this.newPassword || !this.confirmPassword; }

    // ── Handlers de registro ──────────────────────────────────────────────────
    handleUsernameChange(event) { this.username = event.target.value; this.errorMessage = ''; }
    handlePasswordChange(event) { this.password = event.target.value; this.errorMessage = ''; }
    handleEmailChange(event)    { this.email    = event.target.value; this.errorMessage = ''; }

    handleSubmit() {
        const usernameRegex = /^[a-zA-Z0-9_]+$/;
        if (!usernameRegex.test(this.username)) {
            this.errorMessage = 'El nombre de usuario solo puede contener letras, números y guion bajo (_).';
            return;
        }
        if (this.password.length < 4) {
            this.errorMessage = 'La contraseña debe tener al menos 4 caracteres.';
            return;
        }
        if (!this.email.includes('@')) {
            this.errorMessage = 'Ingresa un email válido.';
            return;
        }

        this.isLoading = true;
        this.errorMessage = '';
        this.successMessage = '';
        const submittedUsername = this.username;

        createAccount({ username: this.username, password: this.password, email: this.email })
            .then(result => {
                if (result.success) {
                    this.createdUsername = submittedUsername;
                    this.successMessage  = result.message;
                    this.username = '';
                    this.password = '';
                    this.email    = '';
                } else {
                    this.errorMessage = result.message;
                }
            })
            .catch(error => {
                this.errorMessage = error.body?.message || 'Error inesperado. Verifica que el servidor esté activo.';
            })
            .finally(() => { this.isLoading = false; });
    }

    handleReset() {
        this.successMessage = '';
        this.errorMessage   = '';
        this.createdUsername = '';
    }

    // ── Navegación Forgot Password ────────────────────────────────────────────
    handleShowForgot() {
        this.view         = VIEW_FORGOT_STEP1;
        this.errorMessage = '';
        this.forgotUsername  = '';
        this.forgotOtp       = '';
        this.forgotMaskedEmail = '';
        this.newPassword     = '';
        this.confirmPassword = '';
    }

    handleBackToRegister() {
        this.view         = VIEW_REGISTER;
        this.errorMessage = '';
    }

    // ── Forgot Step 1: pedir OTP ──────────────────────────────────────────────
    handleForgotUsernameChange(event) {
        this.forgotUsername = event.target.value;
        this.errorMessage   = '';
    }

    handleRequestOtp() {
        if (!this.forgotUsername.trim()) return;
        this.isLoading    = true;
        this.errorMessage = '';

        requestOtp({ username: this.forgotUsername.trim() })
            .then(result => {
                if (result.success) {
                    this.forgotMaskedEmail = result.maskedEmail;
                    this.view = VIEW_FORGOT_STEP2;
                } else {
                    this.errorMessage = result.message;
                }
            })
            .catch(error => {
                this.errorMessage = error.body?.message || 'Error al conectar con el servidor.';
            })
            .finally(() => { this.isLoading = false; });
    }

    // ── Forgot Step 2: verificar OTP ─────────────────────────────────────────
    handleOtpChange(event) {
        this.forgotOtp    = event.target.value.replace(/\D/g, '').slice(0, 6);
        event.target.value = this.forgotOtp;
        this.errorMessage = '';
    }

    handleVerifyOtp() {
        if (this.forgotOtp.length !== 6) return;
        this.isLoading    = true;
        this.errorMessage = '';

        verifyOtp({ username: this.forgotUsername.trim(), otp: this.forgotOtp })
            .then(result => {
                if (result.success) {
                    this.view = VIEW_FORGOT_STEP3;
                } else {
                    this.errorMessage = result.message;
                }
            })
            .catch(error => {
                this.errorMessage = error.body?.message || 'Error al verificar el código.';
            })
            .finally(() => { this.isLoading = false; });
    }

    handleResendOtp() {
        this.forgotOtp    = '';
        this.errorMessage = '';
        this.handleRequestOtp();
    }

    // ── Forgot Step 3: nueva contraseña ──────────────────────────────────────
    handleNewPasswordChange(event)     { this.newPassword     = event.target.value; this.errorMessage = ''; }
    handleConfirmPasswordChange(event) { this.confirmPassword = event.target.value; this.errorMessage = ''; }

    handleResetPassword() {
        if (this.newPassword.length < 4) {
            this.errorMessage = 'La contraseña debe tener al menos 4 caracteres.';
            return;
        }
        if (this.newPassword !== this.confirmPassword) {
            this.errorMessage = 'Las contraseñas no coinciden.';
            return;
        }

        this.isLoading    = true;
        this.errorMessage = '';

        resetPassword({
            username:    this.forgotUsername.trim(),
            otp:         this.forgotOtp,
            newPassword: this.newPassword
        })
            .then(result => {
                if (result.success) {
                    this.view = VIEW_FORGOT_SUCCESS;
                } else {
                    this.errorMessage = result.message;
                }
            })
            .catch(error => {
                this.errorMessage = error.body?.message || 'Error al restablecer la contraseña.';
            })
            .finally(() => { this.isLoading = false; });
    }

    handleForgotSuccess() {
        this.view         = VIEW_REGISTER;
        this.errorMessage = '';
        this.forgotUsername  = '';
        this.forgotOtp       = '';
        this.newPassword     = '';
        this.confirmPassword = '';
    }
}
