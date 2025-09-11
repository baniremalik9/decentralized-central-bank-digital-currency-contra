import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Test privacy pool creation",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        
        let block = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'create-pool',
                [
                    types.utf8("Test Privacy Pool"),
                    types.utf8("A test privacy pool for mixing transactions"),
                    types.ascii("DCBC"),
                    types.uint(144) // ~1 day delay
                ],
                deployer.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.uint(1));
    },
});

Clarinet.test({
    name: "Test pool deposit",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Create pool first
        let setupBlock = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'create-pool',
                [
                    types.utf8("Test Privacy Pool"),
                    types.utf8("A test privacy pool for mixing transactions"),
                    types.ascii("DCBC"),
                    types.uint(144)
                ],
                deployer.address
            )
        ]);
        
        // Test deposit
        let block = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'deposit',
                [
                    types.uint(1), // pool-id
                    types.ascii("abcd1234567890abcdef1234567890abcdef1234567890abcdef123456789012"), // commitment
                    types.uint(5000), // amount (above MIN_POOL_DEPOSIT)
                    types.some(types.principal(wallet1.address)) // owner-hint
                ],
                wallet1.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.uint(1));
    },
});

Clarinet.test({
    name: "Test pool mixing",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Setup: Create pool and deposit
        let setupBlock = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'create-pool',
                [
                    types.utf8("Test Privacy Pool"),
                    types.utf8("A test privacy pool for mixing transactions"),
                    types.ascii("DCBC"),
                    types.uint(144)
                ],
                deployer.address
            ),
            Tx.contractCall(
                'transaction-processor', 
                'deposit',
                [
                    types.uint(1),
                    types.ascii("abcd1234567890abcdef1234567890abcdef1234567890abcdef123456789012"),
                    types.uint(5000),
                    types.some(types.principal(wallet1.address))
                ],
                wallet1.address
            )
        ]);
        
        // Test mixing
        let block = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'mix-pool',
                [
                    types.uint(1), // pool-id
                    types.uint(10) // max-count
                ],
                deployer.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.uint(1));
    },
});

Clarinet.test({
    name: "Test withdrawal with nullifier",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        const wallet2 = accounts.get('wallet_2')!;
        
        // Setup: Create pool and deposit
        let setupBlock = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'create-pool',
                [
                    types.utf8("Test Privacy Pool"),
                    types.utf8("A test privacy pool for mixing transactions"),
                    types.ascii("DCBC"),
                    types.uint(144)
                ],
                deployer.address
            ),
            Tx.contractCall(
                'transaction-processor', 
                'deposit',
                [
                    types.uint(1),
                    types.ascii("abcd1234567890abcdef1234567890abcdef1234567890abcdef123456789012"),
                    types.uint(5000),
                    types.some(types.principal(wallet1.address))
                ],
                wallet1.address
            )
        ]);
        
        // Test withdrawal
        let block = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'withdraw',
                [
                    types.uint(1), // pool-id
                    types.ascii("nullifier1234567890abcdef1234567890abcdef1234567890abcdef1234"), // nullifier
                    types.uint(3000), // amount to withdraw
                    types.principal(wallet2.address) // recipient
                ],
                wallet1.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.bool(true));
    },
});

Clarinet.test({
    name: "Test bridge operations",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Test bridge-out
        let block = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'bridge-out',
                [
                    types.uint(50000), // amount
                    types.ascii("ethereum"), // destination
                    types.utf8("Cross-chain transfer test")
                ],
                wallet1.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.bool(true));
    },
});

Clarinet.test({
    name: "Test bridge toggle (admin only)",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Test authorized toggle
        let block1 = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'toggle-bridge',
                [],
                deployer.address
            )
        ]);
        
        assertEquals(block1.receipts.length, 1);
        assertEquals(block1.receipts[0].result.expectOk(), types.bool(false)); // should be disabled now
        
        // Test unauthorized toggle (should fail)
        let block2 = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'toggle-bridge',
                [],
                wallet1.address
            )
        ]);
        
        assertEquals(block2.receipts.length, 1);
        block2.receipts[0].result.expectErr();
    },
});

Clarinet.test({
    name: "Test read-only functions",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Setup: Create pool and deposit
        let setupBlock = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'create-pool',
                [
                    types.utf8("Test Privacy Pool"),
                    types.utf8("A test privacy pool for mixing transactions"),
                    types.ascii("DCBC"),
                    types.uint(144)
                ],
                deployer.address
            ),
            Tx.contractCall(
                'transaction-processor', 
                'deposit',
                [
                    types.uint(1),
                    types.ascii("abcd1234567890abcdef1234567890abcdef1234567890abcdef123456789012"),
                    types.uint(5000),
                    types.some(types.principal(wallet1.address))
                ],
                wallet1.address
            )
        ]);
        
        // Test read-only functions
        let block = chain.mineBlock([
            Tx.contractCall(
                'transaction-processor', 
                'get-pool',
                [types.uint(1)],
                deployer.address
            ),
            Tx.contractCall(
                'transaction-processor', 
                'get-note',
                [types.uint(1)],
                deployer.address
            ),
            Tx.contractCall(
                'transaction-processor', 
                'is-nullifier-spent',
                [types.ascii("testnullifier1234567890abcdef1234567890abcdef1234567890abcd")],
                deployer.address
            ),
            Tx.contractCall(
                'transaction-processor', 
                'get-pool-queue',
                [types.uint(1)],
                deployer.address
            )
        ]);
        
        assertEquals(block.receipts.length, 4);
        // Pool should exist
        block.receipts[0].result.expectSome();
        // Note should exist
        block.receipts[1].result.expectSome();
        // Nullifier should not be spent
        assertEquals(block.receipts[2].result, types.bool(false));
        // Pool queue should exist
        block.receipts[3].result.expectSome();
    },
});
