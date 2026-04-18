import { LightningElement, wire, track } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import topLogo from '@salesforce/resourceUrl/top_logo';
import basePath from '@salesforce/community/basePath';

export default class TopNavBar extends LightningElement {

    topLogoUrl = topLogo;
    @track menuOpen = false;
    @track pageName = '';

    // ── URLs ──────────────────────────────────────────────────────────────────
    get homeUrl()     { return basePath + '/'; }
    get registerUrl() { return basePath + '/registro'; }
    get rankingUrl()  { return basePath + '/rankings'; }
    get downloadUrl() { return basePath + '/descargar'; }
    get discordUrl()  { return 'https://discord.gg/XXXXXXX'; } // Reemplaza con tu link de Discord

    // ── Página activa ─────────────────────────────────────────────────────────
    @wire(CurrentPageReference)
    setPage(ref) {
        this.pageName = ref?.attributes?.name ?? '';
    }

    get homeClass()     { return 'tnav-link' + (this.pageName === 'Home'      ? ' tnav-active' : ''); }
    get registerClass() { return 'tnav-link' + (this.pageName === 'Registro'  ? ' tnav-active' : ''); }
    get rankingClass()  { return 'tnav-link' + (this.pageName === 'Rankings'  ? ' tnav-active' : ''); }

    // ── Menú móvil ────────────────────────────────────────────────────────────
    get burgerClass() { return this.menuOpen ? 'tnav-burger open' : 'tnav-burger'; }
    toggleMenu() { this.menuOpen = !this.menuOpen; }
    closeMenu()  { this.menuOpen = false; }
}
