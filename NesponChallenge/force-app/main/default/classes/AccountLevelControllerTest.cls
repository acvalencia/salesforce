/**
 * @description Clase de pruebas para AccountLevelController.
 *              Cubre: consulta paginada, filtros, cambio de nivel exitoso,
 *              bloqueo por Oportunidad Closed Won, bloqueo Customer-Direct
 *              y éxito parcial.
 */
@isTest
private class AccountLevelControllerTest {

    // ─── Test Data Setup ──────────────────────────────────────────────────────

    @TestSetup
    static void makeData() {
        List<Account> accounts = new List<Account>();

        // 5 cuentas en Level 1 (índice 0-4)
        for (Integer i = 0; i < 5; i++) {
            accounts.add(new Account(
                Name    = 'Test L1 Account ' + i,
                Phone   = '555-100' + i,
                Level__c = 'Level 1'
            ));
        }

        // 5 cuentas en Level 2 (índice 5-9)
        for (Integer i = 0; i < 5; i++) {
            accounts.add(new Account(
                Name    = 'Test L2 Account ' + i,
                Phone   = '555-200' + i,
                Level__c = 'Level 2'
            ));
        }

        // Cuenta Level 2 con Type = Customer - Direct (para prueba de bloqueo de degradación)
        accounts.add(new Account(
            Name    = 'Customer Direct L2',
            Level__c = 'Level 2',
            Type    = 'Customer - Direct'
        ));

        insert accounts;

        // Oportunidad Closed Won ligada a la primera cuenta Level 1
        insert new Opportunity(
            Name      = 'Closed Won Opp',
            AccountId = accounts[0].Id,
            StageName = 'Closed Won',
            CloseDate = Date.today()
        );
    }

    // ─── getAccounts Tests ────────────────────────────────────────────────────

    @isTest
    static void testGetAccountsLevel1_ReturnsCorrectCount() {
        Test.startTest();
        AccountLevelController.AccountResult result =
            AccountLevelController.getAccounts('Level 1', '', '', null, 'Name', 'ASC', 10, 1);
        Test.stopTest();

        System.assertNotEquals(null, result, 'El resultado no debe ser nulo.');
        System.assertEquals(5, result.totalRecords, 'Deben existir 5 cuentas de Level 1.');
        System.assertEquals(5, result.accounts.size(), 'La página debe contener 5 registros.');
    }

    @isTest
    static void testGetAccountsLevel2_ReturnsCorrectCount() {
        Test.startTest();
        AccountLevelController.AccountResult result =
            AccountLevelController.getAccounts('Level 2', '', '', null, 'Name', 'ASC', 10, 1);
        Test.stopTest();

        // 5 cuentas genéricas + 1 Customer Direct = 6
        System.assertEquals(6, result.totalRecords, 'Deben existir 6 cuentas de Level 2.');
    }

    @isTest
    static void testGetAccounts_NameFilter() {
        Test.startTest();
        AccountLevelController.AccountResult result =
            AccountLevelController.getAccounts('Level 1', 'Test L1 Account 0', '', null, 'Name', 'ASC', 10, 1);
        Test.stopTest();

        System.assertEquals(1, result.totalRecords, 'El filtro de nombre debe retornar 1 resultado.');
    }

    @isTest
    static void testGetAccounts_PhoneFilter() {
        Test.startTest();
        AccountLevelController.AccountResult result =
            AccountLevelController.getAccounts('Level 1', '', '555-1001', null, 'Name', 'ASC', 10, 1);
        Test.stopTest();

        System.assertEquals(1, result.totalRecords, 'El filtro de teléfono debe retornar 1 resultado.');
    }

    @isTest
    static void testGetAccounts_Pagination() {
        Test.startTest();
        // Pedir página 1 con tamaño 2 → debe retornar 2 de 5
        AccountLevelController.AccountResult page1 =
            AccountLevelController.getAccounts('Level 1', '', '', null, 'Name', 'ASC', 2, 1);
        // Pedir página 2 con tamaño 2 → debe retornar 2 de 5
        AccountLevelController.AccountResult page2 =
            AccountLevelController.getAccounts('Level 1', '', '', null, 'Name', 'ASC', 2, 2);
        Test.stopTest();

        System.assertEquals(5, page1.totalRecords, 'El total no cambia con la paginación.');
        System.assertEquals(2, page1.accounts.size(), 'Página 1 debe tener 2 registros.');
        System.assertEquals(2, page2.accounts.size(), 'Página 2 debe tener 2 registros.');
    }

    @isTest
    static void testGetAccounts_SortDescending() {
        Test.startTest();
        AccountLevelController.AccountResult result =
            AccountLevelController.getAccounts('Level 1', '', '', null, 'Name', 'DESC', 10, 1);
        Test.stopTest();

        System.assertEquals(5, result.accounts.size());
        // El primer registro debe ser "Test L1 Account 4" (mayor en orden DESC)
        System.assert(result.accounts[0].name >= result.accounts[1].name,
            'Los registros deben estar en orden descendente por nombre.');
    }

    @isTest
    static void testGetAccounts_InvalidSortField_DefaultsToName() {
        Test.startTest();
        AccountLevelController.AccountResult result =
            AccountLevelController.getAccounts('Level 1', '', '', null, 'INVALID_FIELD', 'ASC', 10, 1);
        Test.stopTest();

        System.assertNotEquals(null, result, 'No debe lanzar excepción con campo de orden inválido.');
    }

    // ─── updateAccountLevels Tests ────────────────────────────────────────────

    @isTest
    static void testUpdate_Level1ToLevel2_Success() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test L1 Account 1' LIMIT 1];

        Test.startTest();
        AccountLevelController.UpdateResult result =
            AccountLevelController.updateAccountLevels(new List<Id>{ acc.Id });
        Test.stopTest();

        System.assertEquals(1, result.successCount, 'Debe ser 1 éxito.');
        System.assertEquals(0, result.errorCount,   'No debe haber errores.');

        Account updated = [SELECT Level__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals('Level 2', updated.Level__c, 'El nivel debe haber cambiado a Level 2.');
    }

    @isTest
    static void testUpdate_Level2ToLevel1_Success() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test L2 Account 0' LIMIT 1];

        Test.startTest();
        AccountLevelController.UpdateResult result =
            AccountLevelController.updateAccountLevels(new List<Id>{ acc.Id });
        Test.stopTest();

        System.assertEquals(1, result.successCount);
        Account updated = [SELECT Level__c FROM Account WHERE Id = :acc.Id];
        System.assertEquals('Level 1', updated.Level__c, 'El nivel debe haber cambiado a Level 1.');
    }

    @isTest
    static void testUpdate_BlockedByClosedWonOpportunity() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test L1 Account 0' LIMIT 1];

        Test.startTest();
        AccountLevelController.UpdateResult result =
            AccountLevelController.updateAccountLevels(new List<Id>{ acc.Id });
        Test.stopTest();

        System.assertEquals(0, result.successCount, 'No debe haber éxitos.');
        System.assertEquals(1, result.errorCount,   'Debe haber 1 error por Closed Won.');
        System.assert(result.errorMessages[0].contains('Closed Won'),
            'El mensaje debe mencionar Closed Won.');
    }

    @isTest
    static void testUpdate_BlockedByCustomerDirect_Downgrade() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Customer Direct L2' LIMIT 1];

        Test.startTest();
        AccountLevelController.UpdateResult result =
            AccountLevelController.updateAccountLevels(new List<Id>{ acc.Id });
        Test.stopTest();

        System.assertEquals(0, result.successCount, 'No debe haber éxitos.');
        System.assertEquals(1, result.errorCount,   'Debe haber 1 error por Customer - Direct.');
        System.assert(result.errorMessages[0].contains('Customer - Direct'),
            'El mensaje debe mencionar Customer - Direct.');
    }

    @isTest
    static void testUpdate_PartialSuccess() {
        // Test L1 Account 0 → bloqueado (Closed Won)
        // Test L1 Account 2 → válido
        Account blocked = [SELECT Id FROM Account WHERE Name = 'Test L1 Account 0' LIMIT 1];
        Account valid   = [SELECT Id FROM Account WHERE Name = 'Test L1 Account 2' LIMIT 1];

        Test.startTest();
        AccountLevelController.UpdateResult result =
            AccountLevelController.updateAccountLevels(new List<Id>{ blocked.Id, valid.Id });
        Test.stopTest();

        System.assertEquals(1, result.successCount, 'Debe haber 1 éxito.');
        System.assertEquals(1, result.errorCount,   'Debe haber 1 error.');

        Account updatedValid = [SELECT Level__c FROM Account WHERE Id = :valid.Id];
        System.assertEquals('Level 2', updatedValid.Level__c,
            'La cuenta válida debe haber subido a Level 2.');
    }

    @isTest
    static void testUpdate_EmptyList_ReturnsError() {
        Test.startTest();
        AccountLevelController.UpdateResult result =
            AccountLevelController.updateAccountLevels(new List<Id>());
        Test.stopTest();

        System.assertEquals(0, result.successCount);
        System.assertEquals(1, result.errorCount, 'Debe haber un error por lista vacía.');
    }
}
