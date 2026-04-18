import { LightningElement, wire } from 'lwc';
import topChar from '@salesforce/resourceUrl/top_char';
import basePath from '@salesforce/community/basePath';
import getAccountCount from '@salesforce/apex/TopAccountService.getAccountCount';

export default class TopLanding extends LightningElement {

    _accountCount = '—';

    @wire(getAccountCount)
    wiredCount({ data }) {
        if (data !== undefined) this._accountCount = data;
    }

    get accountCount() { return this._accountCount; }
    get registerUrl()  { return basePath + '/registro'; }
    get downloadUrl()  { return basePath + '/descargar'; }

    get heroBgStyle() {
        return `background-image: url(${topChar}); background-size: cover; background-position: center top;`;
    }
}
