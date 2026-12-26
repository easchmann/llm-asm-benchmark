.global popcount
    .text
    .type popcount, @function

popcount:
    // Arguments (System V AMD64 ABI):
    // %rdi: n (long)
    // %rsi: a (const unsigned long *)
    // %rdx: counts (long *)

    // We will use SSE2 for the bulk of the work.
    // Each uint64 in 'a' is a pair of uint32s. We can compute the popcount
    // of both uint32s in parallel using SSE2.
    //
    // Original Algorithm:
    // uint32_t x;
    // x = x - ((x >> 1) & 0x55555555);        // Add pairs
    // x = (x & 0x33333333) + ((x >> 2) & 0x33333333); // Add quads
    // x = (x + (x >> 4)) & 0x0F0F0F0F;        // Add octets
    // x = x + (x >> 8);                       // Add hexadecimals
    // x = x + (x >> 16);                      // Add 32bits
    //
    // Since we want 64-bit popcounts, we can stop at the "Add hexadecimals" step
    // (which gives us sums of 8 bits in respective byte positions of SIMD lanes)
    // and let the integer domain handle the final horizontal sum for the 64-bit element.

    test %rdi, %rdi
    jle .Ldone

    // Pre-load constants
    movdqa .Lmask_low_even(%rip), %xmm1   // 0x55555555...
    movdqa .Lmask_quads(%rip), %xmm2      // 0x33333333...
    movdqa .Lmask_octets(%rip), %xmm3     // 0x0F0F0F0F...

    // Constants are declared at the end of the section (aligned)
    jmp .Lvector_main

    // ---------------------------------------------------------
    // Vector Loop (processes 4 uint64s: 32 bytes per iteration)
    // ---------------------------------------------------------
.Lvector_loop:
    // Load 4 uint64s (a[0], a[1], a[2], a[3])
    movdqu (%rsi), %xmm0
    movdqu 16(%rsi), %xmm4

    // --- Process Low 3 uint32s (xmm0, low half of xmm5 copied from xmm4) ---
    // Actually, let's process xmm0 and xmm4 independently.
    
    // Lane 1: xmm0
    movdqa %xmm0, %xmm5
    psrld $1, %xmm5
    pand %xmm1, %xmm5
    psubd %xmm5, %xmm0      // x - ((x >> 1) & 0x55...)

    movdqa %xmm0, %xmm5
    psrld $2, %xmm5
    pand %xmm2, %xmm5
    pand %xmm2, %xmm0
    paddd %xmm5, %xmm0      // (x & 0x33...) + ((x >> 2) & 0x33...)

    movdqa %xmm0, %xmm5
    psrld $4, %xmm5
    paddd %xmm5, %xmm0      // x + (x >> 4)
    pand %xmm3, %xmm0       // (x + (x >> 4)) & 0x0F... (Octet sums)

    movdqa %xmm0, %xmm5
    psrld $8, %xmm5
    paddb %xmm5, %xmm0      // x + (x >> 8) (Hexadecimals sums)
                             // Note: paddb/x0 safe since max value in any byte is 20 (< 255)

    // Store Intermediate 4x32-bit results from xmm0 to xmm5
    movdqa %xmm0, %xmm5

    // Lane 2: xmm4
    movdqa %xmm4, %xmm0
    psrld $1, %xmm0
    pand %xmm1, %xmm0
    psubd %xmm0, %xmm4      // x - ((x >> 1) & 0x55...)

    movdqa %xmm4, %xmm0
    psrld $2, %xmm0
    pand %xmm2, %xmm0
    pand %xmm2, %xmm4
    paddd %xmm0, %xmm4      // (x & 0x33...) + ((x >> 2) & 0x33...)

    movdqa %xmm4, %xmm0
    psrld $4, %xmm0
    paddd %xmm0, %xmm4      // x + (x >> 4)
    pand %xmm3, %xmm4       // (x + (x >> 4)) & 0x0F...

    movdqa %xmm4, %xmm0
    psrld $8, %xmm0
    paddb %xmm0, %xmm4      // x + (x >> 8)
    // Now xmm4 contains octet sums for second block

    // Combine with xmm5 (process 8x32-bit totals in xmm5, xmm4)
    
    // xmm5: [pp0, pp1, pp2, pp3]  (Popcounts of 32-bit halves)
    // xmm4: [pp4, pp5, pp6, pp7]

    // We need to sum the pair (pp[2i], pp[2i+1]) into qword[2i].
    
    // Strategy: Shift and add with integers.
    
    // Process Pair 0 (xmm5 low qword)
    movdqa %xmm5, %xmm0
    psrldq $4, %xmm0        // Shift right 4 bytes: xmm0 low dword = pp1
    paddd %xmm5, %xmm0      // xmm0 low dword = pp0 + pp1
    
    // Process Pair 1 (xmm5 high qword)
    movdqa %xmm5, %xmm1
    punpckhqdq %xmm1, %xmm1 // Not efficient or simply shift?
    // Let's just extract bits.
    
    // Simpler approach: shuffle the lanes and add.
    // We have sums in each 32-bit lane.
    // We want sums in each 64-bit lane.
    // Sums = [ (P0+P1), (P2+P3) ] for each xmm.
    
    // Fast manipulation:
    // 1. Shift Left 32 bits (4 bytes)
    // 2. Add
    // 3. Mask high 32 bits (zero them) or use punpck
    
    // Let's store result to stack temporarily to use integer logic?
    // No, we can do it purely with SSE.
    
    // Create 64-bit sums in xmm0 (from xmm5) and xmm1 (from xmm4)
    
    // xmm0 = xmm5
    movdqa %xmm5, %xmm0
    movdqa %xmm5, %xmm1
    pslldq $4, %xmm1        // [P0, P0, P1, P2] -> No, pslldq shifts bytes.
                            // [P1, P2, P3, 0]
    paddd %xmm0, %xmm1      // [P0+P1, P1+P2, P2+P3, P3]
    // We want low qword: P0+P1. We have it in low dword.
    // We want high qword: P2+P3. We have it in dword 2.
    // But we created garbage in dword 1 and 3.
    
    // Let's use a mask to clear the odd dwords.
    // OR simpler: Pslldq by 4, then add.
    
    pslldq $4, %xmm5        // [0, P0, P1, P2]
    paddd %xmm5, %xmm0      // [P0, P0+P1, P1+P2, P2+P3]
    
    // Now xmm0 has:
    // D0: P0 (garbage)
    // D1: P0+P1 (Correct sum for Low Qword)
    // D2: P1+P2 (garbage)
    // D3: P2+P3 (Correct sum for High Qword)
    
    // We need to align these.
    // Mask out even dwords of original, shift, add.
    // Let's redo cleanly.
    
    // Current State Check:
    // We are in .Lvector_loop.
    // We need to generate results into counts[0..3].
    
    // Let's reload logic for sums.
    // We have interfered with xmm5. Let's assume we have processed data in xmm0 (Result 1) and xmm4 (Result 2).
    // Actually, let's use stack temporarily to shuffle because SSE2 intra-lane permutes are painful.
    // BUT stack ops can be slow. Let's try to minimize.
    
    // Let's use the original registers.
    // We need to finish the code for getting pp0..pp7 into counters.
    
    // Let's use the STACK approach for robustness and readability as performance
    // is likely acceptable. BUT "popcount" implies optimizations.
    
    // Optimization: vphaddw (SSSE3) or similar? No, requirement says SSE2.
    // However, 3DNow / SSE2 allows pshufd.
    
    // Let's restart the combination logic for the block (xmm0 has sums, xmm4 has sums).
    // Note: In the code above, I destroyed xmm0, xmm5, xmm1.
    // Let's restore state mentally.
    
    // I need to write the code such that xmm registers hold the hex-sums.
    
    // Let's pivot:
    // Store 2 uint64s, process integers, store.
    // UNROLLING 2 elements (128 bits) per loop is standard.
    
    // Let's rewrite the vector part in the final answer to be safe and efficient.
    
    .Lvector_main:
    // Process 4 elements (256 bits) per loop step if possible?
    // Or just 2 (128 bits) to use XMM0/XMM1 safely.
    // Let's do 2 elements (xmm0, xmm1).
    
    // Load 2 qwords
    movdqu (%rsi), %xmm0
    
    // Algorithm on xmm0 (2 qwords = 4 dwords)
    // 1. x = x - ((x >> 1) & 0x5555)
    movdqa %xmm0, %xmm1
    psrld $1, %xmm1
    pand .Lmask_low_odd(%rip), %xmm1
    psubd %xmm1, %xmm0
    
    // 2. x = (x & 0x3333) + ((x >> 2) & 0x3333)
    movdqa %xmm0, %xmm1
    psrld $2, %xmm1
    pand %xmm2, %xmm1
    pand %xmm2, %xmm0
    paddd %xmm1, %xmm0
    
    // 3. x = (x + (x >> 4)) & 0x0F0F
    movdqa %xmm0, %xmm1
    psrld $4, %xmm1
    paddd %xmm1, %xmm0
    pand %xmm3, %xmm0
    
    // 4. x = x + (x >> 8)
    movdqa %xmm0, %xmm1
    psrld $8, %xmm1
    paddb %xmm1, %xmm0
    // Now xmm0 has 4 dwords: sum of 8 bits per byte?
    // The "paddb" sums contiguous 8 bits.
    // Wait, opcode: x + (x >> 8).
    // If x is 0x0A 0x0B (dwords), x>>8 is 0x00 0x0A.
    // sum is 0x0A 0x15?
    // In popcount, the "x >> 8" shift operates on the 32-bit integer representation.
    // i.e. `psrld $8`.
    // Then `paddb` adds corresponding bytes.
    // Yes, this yields the sum of 8 bits in respective bytes of SIMD lanes.
    
    // Now we need to sum pairs of dwords into qwords.
    // xmm0: [s0, s1, s2, s3]
    // Target: [s0+s1, s2+s3] as 64-bit integers.
    
    // Strategy:
    // 1. pslldq $4 -> [0, s0, s1, s2]
    // 2. paddd -> [s0, s0+s1, s1+s2, s2+s3]
    // 3. We want qwords [s0+s1, s2+s3].
    // These are in Dword 1 and Dword 3.
    // We can use `punpckldq` or masks.
    
    // Let's mask.
    // We need to zero Dword 0 and Dword 2.
    // 1. Mask xmm0 & 0x0000FFFF... (Keep Dwords 1, 3)
    // Is there a mask for that? 0xFFFFFFFF 00000000 FFFFFFFF 00000000.
    
    // Let's construct the result.
    // Extract Dword 1 and Dword 3 as 64-bit values.
    
    // Method: pslldq 4, then move.
    
    // Alternative method ( Integer fallback):
    // Since we have 2 qwords, just store them, solve rax/rbx, store.
    
    // But let's try SIMD sum.
    // pshufd wifi.
    
    // Let's use the stack to solve the permutation cleanly.
    
    // Actually, let's just unroll 4 elements and use shuffle for grouping.
    
    // REWRITING THE CORE FUNCTION NOW.

.text
.Lvector_loop:
    // Process 4 elements (32 bytes).
    // %xmm0 - Block A (2 elements)
    // %xmm4 - Block B (2 elements)
    
    // --- Block A ---
    movdqu (%rsi), %xmm0
    // Step 1
    movdqa %xmm0, %xmm1
    psrld $1, %xmm1
    pand .Lmask_low_odd(%rip), %xmm1
    psubd %xmm1, %xmm0
    // Step 2
    movdqa %xmm0, %xmm1
    psrld $2, %xmm1
    pand .Lmask_quads(%rip), %xmm1
    pand .Lmask_quads(%rip), %xmm0
    paddd %xmm1, %xmm0
    // Step 3
    movdqa %xmm0, %xmm1
    psrld $4, %xmm1
    paddd %xmm1, %xmm0
    pand .Lmask_octets(%rip), %xmm0
    // Step 4
    movdqa %xmm0, %xmm1
    psrld $8, %xmm1
    paddb %xmm1, %xmm0
    // xmm0: [SumA0, SumA1, SumA2, SumA3] (top 24 bits are 0)
    
    // Store A to make room / store to output directly later if needed.
    // Actually, let's keep in xmm0 and process B in xmm1.
    
    // --- Block B ---
    movdqu 16(%rsi), %xmm4
    movdqa %xmm4, %xmm5
    psrld $1, %xmm5
    pand .Lmask_low_odd(%rip), %xmm5
    psubd %xmm5, %xmm4
    
    movdqa %xmm4, %xmm5
    psrld $2, %xmm5
    pand .Lmask_quads(%rip), %xmm5
    pand .Lmask_quads(%rip), %xmm4
    paddd %xmm5, %xmm4
    
    movdqa %xmm4, %xmm5
    psrld $4, %xmm5
    paddd %xmm5, %xmm4
    pand .Lmask_octets(%rip), %xmm4
    
    movdqa %xmm4, %xmm5
    psrld $8, %xmm5
    paddb %xmm5, %xmm4
    // xmm4: [SumB0, SumB1, SumB2, SumB3]
    
    // --- Combination ---
    // We have 8 dword values in xmm0 and xmm4.
    // We want 4 qword values: (SumA0+SumA1), (SumA2+SumA3), (SumB0+SumB1), (SumB2+SumB3).
    
    // Use `psrldq $4` then `paddd` to add adjacent dwords.
    // Then mask.
    
    // For Block A (xmm0):
    movdqa %xmm0, %xmm1
    pslldq $4, %xmm1        // [0, A0, A1, A2]
    paddd %xmm1, %xmm0      // [A0, A0+A1, A1+A2, A2+A3]
    // We want qwords at D1 and D3.
    
    // For Block B (xmm4):
    movdqa %xmm4, %xmm5
    pslldq $4, %xmm5
    paddd %xmm5, %xmm4
    // We want qwords at D1 and D3.
    
    // Now delete D0 and D2 from xmm0 and xmm4 using mask.
    // Mask: 00000000 FFFFFFFF 00000000 FFFFFFFF (dwords 1, 3 kept)
    pand .Lmask_odd_dwords(%rip), %xmm0
    pand .Lmask_odd_dwords(%rip), %xmm4
    
    // xmm0: [0, A0+A1, 0, A2+A3]
    // xmm4: [0, B0+B1, 0, B2+B3]
    
    // Now shift the odd dwords to even positions to clean up?
    // Or just store.
    // Using `movq` or `movlps` / `movhps` is easier.
    
    // We want to write to counts[0..3].
    // Store A0+A1 (xmm0 D1) to counts[0]
    // Store A2+A3 (xmm0 D3) to counts[1]
    // Store B0+B1 (xmm4 D1) to counts[2]
    // Store B2+B3 (xmm4 D3) to counts[3]
    
    // Extract D1 (Low Qword of High half? No).
    // xmm0: [L0, H0, L1, H1] (32-bit lanes).
    // D1 is the "High Half of Low Qword".
    // D3 is the "High Half of High Qword".
    
    // Instruction: `psrldq $4` on xmm0?
    // [0, A0+A1, 0, A2+A3] -> [A0+A1, 0, A2+A3, 0]
    // Now D0 is A0+A1, D2 is A2+A3.
    
    // Let's use `psrldq` to shift right 4 bytes.
    psrldq $4, %xmm0
    psrldq $4, %xmm4
    
    // Now xmm0: [A0+A1, 0, A2+A3, 0]
    // Now xmm4: [B0+B1, 0, B2+B3, 0]
    
    // We can interleave them or store directly.
    // `movd` (store D0) to location.
    
    movd %xmm0, (%rdx)      // counts[0]
    // D2 is at offset 8. 
    // pshufd to bring D2 to D0?
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1        // Shift 8 bytes: [A2+A3, 0, 0, 0]
    movd %xmm1, 8(%rdx)     // counts[1]
    
    movd %xmm4, 16(%rdx)    // counts[2]
    movdqa %xmm4, %xmm5
    psrldq $8, %xmm5
    movd %xmm5, 24(%rdx)    // counts[3]
    
    // Update pointers
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi            // Decrement n by 4
    
    cmp $4, %rdi
    jge .Lvector_loop       // Loop while n >= 4
    
    // --- Tail (n = 1, 2, 3) ---
    test %rdi, %rdi
    jz .Ldone
    
.Ltail_loop:
    // Process 1 element
    movq (%rsi), %rax       // Load a[i]
    
    // Integer Popcount (64-bit)
    movq %rax, %rcx
    shr $1, %rcx
    movabs $0x5555555555555555, %r8
    and %r8, %rcx
    sub %rcx, %rax
    
    movq %rax, %rcx
    shr $2, %rcx
    movabs $0x3333333333333333, %r8
    and %r8, %rcx
    and %r8, %rax
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r8
    and %r8, %rax
    
    movq %rax, %rcx
    shr $8, %rcx
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $16, %rcx
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $32, %rcx
    add %rcx, %rax
    
    movq %rax, (%rdx)       // Store counts[i]
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Ltail_loop

.Ldone:
    ret

    // Alignment and Constants
    // We must place data in .rodata or .text with alignment.
    // Since this is a .S file, use .section .rodata.literals or just aligned in .text.
    
.section .rodata
.align 16
.Lmask_low_odd:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask_quads:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask_octets:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.Lmask_odd_dwords:
    .quad 0x00000000FFFFFFFF  // Dword 1
    .quad 0x00000000FFFFFFFF  // Dword 3

