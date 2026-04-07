/**
 * @description JavaScript controller para el LWC AccountLevelManager.
 *              Gestiona estado de dos tablas paginadas, filtros, ordenación,
 *              selección de registros, modal de confirmación y llamadas Apex.
 */
import { LightningElement, track } from 'lwc';
import { ShowToastEvent }           from 'lightning/platformShowToastEvent';
import getAccounts                  from '@salesforce/apex/AccountLevelController.getAccounts';
import updateAccountLevels          from '@salesforce/apex/AccountLevelController.updateAccountLevels';

// ─── Column definition ────────────────────────────────────────────────────────
// fieldName 'lastModifiedByName' → se mapea a 'LastModifiedDate' en el servidor
const COLUMNS = [
    {
        label:     'Account Name',
        fieldName: 'name',
        type:      'text',
        sortable:  true,
    },
    {
        label:     'Phone Number',
        fieldName: 'phone',
        type:      'phone',
        sortable:  false,
    },
    {
        label:     'Last Modified By',
        fieldName: 'lastModifiedByName',
        type:      'text',
        sortable:  true,
    },
];

/** Mapa de fieldName del datatable → nombre de campo SOQL para ordenación. */
const SORT_FIELD_MAP = {
    name:               'Name',
    lastModifiedByName: 'LastModifiedDate',
};

const PAGE_SIZE       = 10;
const DEBOUNCE_DELAY  = 400; // ms

export default class AccountLevelManager extends LightningElement {

    // ── Columns ───────────────────────────────────────────────────────────────
    columns = COLUMNS;

    // ── Loading state ─────────────────────────────────────────────────────────
    _loadingCount = 0;

    get isLoading() {
        return this._loadingCount > 0;
    }

    _startLoading() { this._loadingCount++; }
    _stopLoading()  { this._loadingCount = Math.max(0, this._loadingCount - 1); }

    // ── Modal ─────────────────────────────────────────────────────────────────
    showModal = false;

    // ── Global Owner filter ───────────────────────────────────────────────────
    globalOwnerValue = null;
    globalOwnerId    = null;

    // ══════════════════════════════════════════════════════════════════════════
    // LEVEL 1 STATE
    // ══════════════════════════════════════════════════════════════════════════
    @track level1Records       = [];
    level1TotalRecords         = 0;
    level1CurrentPage          = 1;
    level1SortField            = 'Name';          // Campo Apex
    level1SortedBy             = 'name';           // fieldName datatable
    level1SortDirection        = 'asc';
    level1NameFilter           = '';
    level1PhoneFilter          = '';
    level1SelectedIds          = [];
    level1SelectedRecords      = [];

    // ══════════════════════════════════════════════════════════════════════════
    // LEVEL 2 STATE
    // ══════════════════════════════════════════════════════════════════════════
    @track level2Records       = [];
    level2TotalRecords         = 0;
    level2CurrentPage          = 1;
    level2SortField            = 'Name';
    level2SortedBy             = 'name';
    level2SortDirection        = 'asc';
    level2NameFilter           = '';
    level2PhoneFilter          = '';
    level2SelectedIds          = [];
    level2SelectedRecords      = [];

    // ── Debounce timers ───────────────────────────────────────────────────────
    _debounceTimers = {};

    // ══════════════════════════════════════════════════════════════════════════
    // LIFECYCLE
    // ══════════════════════════════════════════════════════════════════════════

    connectedCallback() {
        this._loadBothLevels();
    }

    // ══════════════════════════════════════════════════════════════════════════
    // COMPUTED GETTERS — Level 1
    // ══════════════════════════════════════════════════════════════════════════

    get level1TotalPages() {
        return Math.max(1, Math.ceil(this.level1TotalRecords / PAGE_SIZE));
    }
    get level1PrevDisabled() {
        return this.level1CurrentPage <= 1 || this.isLoading;
    }
    get level1NextDisabled() {
        return this.level1CurrentPage >= this.level1TotalPages || this.isLoading;
    }
    get level1NoRecords() {
        return !this.isLoading && this.level1Records.length === 0;
    }

    // ══════════════════════════════════════════════════════════════════════════
    // COMPUTED GETTERS — Level 2
    // ══════════════════════════════════════════════════════════════════════════

    get level2TotalPages() {
        return Math.max(1, Math.ceil(this.level2TotalRecords / PAGE_SIZE));
    }
    get level2PrevDisabled() {
        return this.level2CurrentPage <= 1 || this.isLoading;
    }
    get level2NextDisabled() {
        return this.level2CurrentPage >= this.level2TotalPages || this.isLoading;
    }
    get level2NoRecords() {
        return !this.isLoading && this.level2Records.length === 0;
    }

    // ══════════════════════════════════════════════════════════════════════════
    // COMPUTED GETTERS — Selección y Botón
    // ══════════════════════════════════════════════════════════════════════════

    get selectedCount() {
        return this.level1SelectedIds.length + this.level2SelectedIds.length;
    }
    get hasSelections() {
        return this.selectedCount > 0;
    }
    get isUpdateDisabled() {
        return this.selectedCount === 0 || this.isLoading;
    }

    /**
     * Lista de resumen para el modal: muestra nombre y el cambio de nivel.
     */
    get selectedAccountSummary() {
        const items = [];
        this.level1SelectedRecords.forEach(r =>
            items.push({ id: r.id, label: `${r.name} → Level 1 ➜ Level 2` })
        );
        this.level2SelectedRecords.forEach(r =>
            items.push({ id: r.id, label: `${r.name} → Level 2 ➜ Level 1` })
        );
        return items;
    }

    // ══════════════════════════════════════════════════════════════════════════
    // DATA LOADING
    // ══════════════════════════════════════════════════════════════════════════

    _loadBothLevels() {
        this._loadLevel1();
        this._loadLevel2();
    }

    _loadLevel1() {
        this._startLoading();
        getAccounts({
            level:         'Level 1',
            nameFilter:    this.level1NameFilter,
            phoneFilter:   this.level1PhoneFilter,
            ownerId:       this.globalOwnerId,
            sortBy:        this.level1SortField,
            sortDirection: this.level1SortDirection.toUpperCase(),
            pageSize:      PAGE_SIZE,
            pageNumber:    this.level1CurrentPage,
        })
        .then(result => {
            this.level1Records      = result.accounts;
            this.level1TotalRecords = result.totalRecords;
        })
        .catch(error => {
            this._showToast('Error', 'Error cargando Level 1: ' + this._extractError(error), 'error');
        })
        .finally(() => {
            this._stopLoading();
        });
    }

    _loadLevel2() {
        this._startLoading();
        getAccounts({
            level:         'Level 2',
            nameFilter:    this.level2NameFilter,
            phoneFilter:   this.level2PhoneFilter,
            ownerId:       this.globalOwnerId,
            sortBy:        this.level2SortField,
            sortDirection: this.level2SortDirection.toUpperCase(),
            pageSize:      PAGE_SIZE,
            pageNumber:    this.level2CurrentPage,
        })
        .then(result => {
            this.level2Records      = result.accounts;
            this.level2TotalRecords = result.totalRecords;
        })
        .catch(error => {
            this._showToast('Error', 'Error cargando Level 2: ' + this._extractError(error), 'error');
        })
        .finally(() => {
            this._stopLoading();
        });
    }

    // ══════════════════════════════════════════════════════════════════════════
    // FILTER HANDLERS
    // ══════════════════════════════════════════════════════════════════════════

    handleOwnerChange(event) {
        this.globalOwnerValue = event.detail.recordId || null;
        this.globalOwnerId    = event.detail.recordId || null;
        this._resetPages();
        this._loadBothLevels();
    }

    handleLevel1NameChange(event) {
        this.level1NameFilter   = event.target.value;
        this.level1CurrentPage  = 1;
        this._debounce('l1name', () => this._loadLevel1(), DEBOUNCE_DELAY);
    }

    handleLevel1PhoneChange(event) {
        this.level1PhoneFilter  = event.target.value;
        this.level1CurrentPage  = 1;
        this._debounce('l1phone', () => this._loadLevel1(), DEBOUNCE_DELAY);
    }

    handleLevel2NameChange(event) {
        this.level2NameFilter   = event.target.value;
        this.level2CurrentPage  = 1;
        this._debounce('l2name', () => this._loadLevel2(), DEBOUNCE_DELAY);
    }

    handleLevel2PhoneChange(event) {
        this.level2PhoneFilter  = event.target.value;
        this.level2CurrentPage  = 1;
        this._debounce('l2phone', () => this._loadLevel2(), DEBOUNCE_DELAY);
    }

    handleClearFilters() {
        this.level1NameFilter  = '';
        this.level1PhoneFilter = '';
        this.level2NameFilter  = '';
        this.level2PhoneFilter = '';
        this.globalOwnerId     = null;
        this.globalOwnerValue  = null;
        this._resetPages();
        this._loadBothLevels();
    }

    // ══════════════════════════════════════════════════════════════════════════
    // SORT HANDLERS
    // ══════════════════════════════════════════════════════════════════════════

    handleLevel1Sort(event) {
        const { fieldName, sortDirection } = event.detail;
        this.level1SortedBy      = fieldName;
        this.level1SortField     = SORT_FIELD_MAP[fieldName] || 'Name';
        this.level1SortDirection = sortDirection;
        this.level1CurrentPage   = 1;
        this._loadLevel1();
    }

    handleLevel2Sort(event) {
        const { fieldName, sortDirection } = event.detail;
        this.level2SortedBy      = fieldName;
        this.level2SortField     = SORT_FIELD_MAP[fieldName] || 'Name';
        this.level2SortDirection = sortDirection;
        this.level2CurrentPage   = 1;
        this._loadLevel2();
    }

    // ══════════════════════════════════════════════════════════════════════════
    // PAGINATION HANDLERS
    // ══════════════════════════════════════════════════════════════════════════

    handleLevel1PrevPage() {
        if (this.level1CurrentPage > 1) {
            this.level1CurrentPage--;
            this._loadLevel1();
        }
    }
    handleLevel1NextPage() {
        if (this.level1CurrentPage < this.level1TotalPages) {
            this.level1CurrentPage++;
            this._loadLevel1();
        }
    }

    handleLevel2PrevPage() {
        if (this.level2CurrentPage > 1) {
            this.level2CurrentPage--;
            this._loadLevel2();
        }
    }
    handleLevel2NextPage() {
        if (this.level2CurrentPage < this.level2TotalPages) {
            this.level2CurrentPage++;
            this._loadLevel2();
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    // SELECTION HANDLERS
    // ══════════════════════════════════════════════════════════════════════════

    handleLevel1Selection(event) {
        this.level1SelectedRecords = event.detail.selectedRows;
        this.level1SelectedIds     = this.level1SelectedRecords.map(r => r.id);
    }

    handleLevel2Selection(event) {
        this.level2SelectedRecords = event.detail.selectedRows;
        this.level2SelectedIds     = this.level2SelectedRecords.map(r => r.id);
    }

    // ══════════════════════════════════════════════════════════════════════════
    // UPDATE — MODAL + CONFIRM
    // ══════════════════════════════════════════════════════════════════════════

    handleUpdateClick() {
        if (this.selectedCount === 0) {
            this._showToast('Aviso', 'Selecciona al menos una cuenta para actualizar.', 'warning');
            return;
        }
        this.showModal = true;
    }

    handleModalCancel() {
        this.showModal = false;
    }

    handleConfirmUpdate() {
        this.showModal = false;
        this._startLoading();

        const allIds = [
            ...this.level1SelectedIds,
            ...this.level2SelectedIds,
        ];

        updateAccountLevels({ accountIds: allIds })
            .then(result => {
                // Limpiar selecciones
                this._clearSelections();

                // Toast según resultado
                if (result.successCount > 0 && result.errorCount === 0) {
                    this._showToast(
                        'Éxito',
                        `${result.successCount} cuenta(s) actualizadas correctamente.`,
                        'success'
                    );
                } else if (result.successCount > 0 && result.errorCount > 0) {
                    this._showToast(
                        'Éxito parcial',
                        `${result.successCount} actualizadas. ${result.errorCount} con errores:\n`
                        + result.errorMessages.join('\n'),
                        'warning'
                    );
                } else {
                    this._showToast(
                        'Error',
                        `No se pudo actualizar ninguna cuenta:\n${result.errorMessages.join('\n')}`,
                        'error'
                    );
                }

                // Recargar ambas tablas
                this._loadBothLevels();
            })
            .catch(error => {
                this._showToast('Error', 'Fallo inesperado: ' + this._extractError(error), 'error');
            })
            .finally(() => {
                this._stopLoading();
            });
    }

    // ══════════════════════════════════════════════════════════════════════════
    // PRIVATE UTILITIES
    // ══════════════════════════════════════════════════════════════════════════

    _showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant, mode: 'dismissable' }));
    }

    _extractError(error) {
        if (error?.body?.message)  return error.body.message;
        if (error?.message)        return error.message;
        return JSON.stringify(error);
    }

    _debounce(key, fn, delay) {
        clearTimeout(this._debounceTimers[key]);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._debounceTimers[key] = setTimeout(fn, delay);
    }

    _resetPages() {
        this.level1CurrentPage = 1;
        this.level2CurrentPage = 1;
    }

    _clearSelections() {
        this.level1SelectedIds     = [];
        this.level2SelectedIds     = [];
        this.level1SelectedRecords = [];
        this.level2SelectedRecords = [];
    }
}
