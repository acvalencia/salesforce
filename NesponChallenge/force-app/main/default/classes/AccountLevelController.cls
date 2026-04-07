/**
 * @description Controller Apex para el componente LWC AccountLevelManager.
 *              Gestiona la consulta paginada/filtrada/ordenada de cuentas por nivel
 *              y el cambio de nivel con validaciones de negocio server-side.
 * @author      Nespon Challenge
 */
public with sharing class AccountLevelController {

    // ─── Inner Classes ────────────────────────────────────────────────────────

    /** Wrapper para exponer datos de Account al componente LWC. */
    public class AccountWrapper {
        @AuraEnabled public Id     id;
        @AuraEnabled public String name;
        @AuraEnabled public String phone;
        @AuraEnabled public String lastModifiedByName;
    }

    /** Resultado paginado de cuentas. */
    public class AccountResult {
        @AuraEnabled public List<AccountWrapper> accounts;
        @AuraEnabled public Integer              totalRecords;

        public AccountResult() {
            accounts     = new List<AccountWrapper>();
            totalRecords = 0;
        }
    }

    /** Resultado de la operación de actualización con soporte de éxito parcial. */
    public class UpdateResult {
        @AuraEnabled public Integer      successCount;
        @AuraEnabled public Integer      errorCount;
        @AuraEnabled public List<String> successMessages;
        @AuraEnabled public List<String> errorMessages;

        public UpdateResult() {
            successCount    = 0;
            errorCount      = 0;
            successMessages = new List<String>();
            errorMessages   = new List<String>();
        }
    }

    // ─── Constants ────────────────────────────────────────────────────────────

    private static final Set<String> VALID_SORT_FIELDS = new Set<String>{
        'Name', 'LastModifiedDate'
    };
    private static final Set<String> VALID_DIRECTIONS = new Set<String>{
        'ASC', 'DESC'
    };
    private static final Integer MAX_PAGE_SIZE = 200;
    private static final Integer DEFAULT_PAGE_SIZE = 10;

    // ─── Public Methods ───────────────────────────────────────────────────────

    /**
     * @description Recupera cuentas filtradas, ordenadas y paginadas para un nivel dado.
     *
     * @param level          Nivel de la cuenta ('Level 1' o 'Level 2').
     * @param nameFilter     Texto libre para filtrar por nombre (LIKE).
     * @param phoneFilter    Texto libre para filtrar por teléfono (LIKE).
     * @param ownerId        Id del propietario para filtro global (nullable).
     * @param sortBy         Campo de ordenación: 'Name' | 'LastModifiedDate'.
     * @param sortDirection  Dirección: 'ASC' | 'DESC'.
     * @param pageSize       Registros por página (1–200).
     * @param pageNumber     Número de página (base 1).
     * @return AccountResult con la lista de wrappers y el total de registros.
     */
    @AuraEnabled
    public static AccountResult getAccounts(
        String  level,
        String  nameFilter,
        String  phoneFilter,
        String  ownerId,
        String  sortBy,
        String  sortDirection,
        Integer pageSize,
        Integer pageNumber
    ) {
        // --- Sanitize & validate inputs ---
        String safeSortField = VALID_SORT_FIELDS.contains(sortBy)
            ? sortBy
            : 'Name';

        String safeSortDir = (sortDirection != null
            && VALID_DIRECTIONS.contains(sortDirection.toUpperCase()))
            ? sortDirection.toUpperCase()
            : 'ASC';

        Integer safePageSize = (pageSize != null && pageSize > 0 && pageSize <= MAX_PAGE_SIZE)
            ? pageSize
            : DEFAULT_PAGE_SIZE;

        Integer safePageNum = (pageNumber != null && pageNumber > 0)
            ? pageNumber
            : 1;

        Integer offset = (safePageNum - 1) * safePageSize;

        // --- Build dynamic WHERE clause ---
        // 'level' is bound via SOQL bind variable to prevent injection
        String whereClause = 'Level__c = :level';

        if (String.isNotBlank(nameFilter)) {
            String safeName = '%' + String.escapeSingleQuotes(nameFilter) + '%';
            whereClause += ' AND Name LIKE \'' + safeName + '\'';
        }

        if (String.isNotBlank(phoneFilter)) {
            String safePhone = '%' + String.escapeSingleQuotes(phoneFilter) + '%';
            whereClause += ' AND Phone LIKE \'' + safePhone + '\'';
        }

        if (String.isNotBlank(ownerId)) {
            // ownerId is bound via SOQL bind variable
            whereClause += ' AND OwnerId = :ownerId';
        }

        // --- Execute count query ---
        String countQuery = 'SELECT COUNT() FROM Account WHERE ' + whereClause;
        Integer total = Database.countQuery(countQuery);

        // --- Execute data query ---
        String dataQuery =
            'SELECT Id, Name, Phone, LastModifiedBy.Name '
          + 'FROM Account '
          + 'WHERE ' + whereClause
          + ' ORDER BY ' + safeSortField + ' ' + safeSortDir
          + ' LIMIT '  + safePageSize
          + ' OFFSET ' + offset;

        List<Account> accounts = Database.query(dataQuery);

        // --- Map to wrapper ---
        AccountResult result = new AccountResult();
        result.totalRecords = total;

        for (Account acc : accounts) {
            AccountWrapper w  = new AccountWrapper();
            w.id               = acc.Id;
            w.name             = acc.Name;
            w.phone            = acc.Phone;
            w.lastModifiedByName = acc.LastModifiedBy?.Name;
            result.accounts.add(w);
        }

        return result;
    }

    /**
     * @description Cambia el nivel de las cuentas seleccionadas (Level 1↔Level 2),
     *              aplicando validaciones de negocio con soporte de éxito parcial.
     *
     * Business Rules:
     *   1. No se permite cambio de nivel si la cuenta tiene Oportunidades en
     *      StageName = 'Closed Won'.
     *   2. No se permite degradar de Level 2 → Level 1 si el tipo de cuenta
     *      es 'Customer - Direct'.
     *
     * @param accountIds Lista de Ids de Account a actualizar.
     * @return UpdateResult con contadores y mensajes por registro.
     */
    @AuraEnabled
    public static UpdateResult updateAccountLevels(List<Id> accountIds) {
        UpdateResult result = new UpdateResult();

        if (accountIds == null || accountIds.isEmpty()) {
            result.errorMessages.add('No se proporcionaron cuentas para actualizar.');
            result.errorCount++;
            return result;
        }

        // Query accounts with related Closed Won opportunities
        List<Account> accounts = [
            SELECT Id, Name, Level__c, Type,
                (SELECT Id FROM Opportunities WHERE StageName = 'Closed Won' LIMIT 1)
            FROM Account
            WHERE Id IN :accountIds
        ];

        List<Account> toUpdate = new List<Account>();

        for (Account acc : accounts) {

            // ── Business Rule 1: Block if has Closed Won Opportunities ──────
            if (!acc.Opportunities.isEmpty()) {
                result.errorMessages.add(
                    acc.Name + ': No se puede cambiar el nivel — la cuenta tiene Oportunidades en estado "Closed Won".'
                );
                result.errorCount++;
                continue;
            }

            // ── Business Rule 2: Block downgrade Level 2 → Level 1 for Customer - Direct ──
            if (acc.Level__c == 'Level 2' && acc.Type == 'Customer - Direct') {
                result.errorMessages.add(
                    acc.Name + ': No se puede degradar de Level 2 a Level 1 — el tipo de cuenta es "Customer - Direct".'
                );
                result.errorCount++;
                continue;
            }

            // ── Toggle level ─────────────────────────────────────────────────
            acc.Level__c = (acc.Level__c == 'Level 1') ? 'Level 2' : 'Level 1';
            toUpdate.add(acc);
        }

        // ── Partial DML with Database.update(allOrNone = false) ──────────────
        if (!toUpdate.isEmpty()) {
            Database.SaveResult[] saveResults = Database.update(toUpdate, false);

            for (Integer i = 0; i < saveResults.size(); i++) {
                if (saveResults[i].isSuccess()) {
                    result.successMessages.add(
                        toUpdate[i].Name + ': Nivel actualizado correctamente a ' + toUpdate[i].Level__c + '.'
                    );
                    result.successCount++;
                } else {
                    String errMsg = '';
                    for (Database.Error err : saveResults[i].getErrors()) {
                        errMsg += err.getMessage() + ' ';
                    }
                    result.errorMessages.add(
                        toUpdate[i].Name + ': Falló la actualización — ' + errMsg.trim()
                    );
                    result.errorCount++;
                }
            }
        }

        return result;
    }
}
