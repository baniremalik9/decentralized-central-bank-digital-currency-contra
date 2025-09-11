import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Test governance token initialization",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'initialize-governance',
                [
                    types.list([types.principal(wallet1.address)]),
                    types.list([types.uint(1000000)])
                ],
                deployer.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.bool(true));
    },
});

Clarinet.test({
    name: "Test governance token staking",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Initialize governance tokens first
        let setupBlock = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'initialize-governance',
                [
                    types.list([types.principal(wallet1.address)]),
                    types.list([types.uint(1000000)])
                ],
                deployer.address
            )
        ]);
        
        // Test staking
        let block = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'stake-governance-tokens',
                [types.uint(500000)],
                wallet1.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.bool(true));
    },
});

Clarinet.test({
    name: "Test proposal creation",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Setup: Initialize and stake tokens
        let setupBlock = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'initialize-governance',
                [
                    types.list([types.principal(wallet1.address)]),
                    types.list([types.uint(1000000)])
                ],
                deployer.address
            ),
            Tx.contractCall(
                'currency-management', 
                'stake-governance-tokens',
                [types.uint(500000)],
                wallet1.address
            )
        ]);
        
        // Test proposal creation
        let block = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'create-proposal',
                [
                    types.ascii("interest-rate"),
                    types.utf8("Test Proposal"),
                    types.utf8("This is a test proposal to change interest rate"),
                    types.uint(350)
                ],
                wallet1.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.uint(1));
    },
});

Clarinet.test({
    name: "Test currency minting",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        // Test minting currency (will fail without proper collateral setup)
        let block = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'mint-currency',
                [
                    types.uint(1),
                    types.uint(1000000),
                    types.uint(500000)
                ],
                wallet1.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        // This should fail because no collateral asset is registered
        block.receipts[0].result.expectErr();
    },
});

Clarinet.test({
    name: "Test minting pause toggle",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        
        let block = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'toggle-minting-pause',
                [],
                deployer.address
            )
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), types.bool(true));
    },
});

Clarinet.test({
    name: "Test read-only functions",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall(
                'currency-management', 
                'get-user-balance',
                [types.principal(wallet1.address)],
                deployer.address
            ),
            Tx.contractCall(
                'currency-management', 
                'get-total-supply',
                [],
                deployer.address
            ),
            Tx.contractCall(
                'currency-management', 
                'get-minting-paused',
                [],
                deployer.address
            )
        ]);
        
        assertEquals(block.receipts.length, 3);
        // User balance should be none initially
        assertEquals(block.receipts[0].result, types.none());
        // Total supply should be 0 initially
        assertEquals(block.receipts[1].result, types.uint(0));
        // Minting should not be paused initially
        assertEquals(block.receipts[2].result, types.bool(false));
    },
});
