        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        // %rdi = n (number of elements), %rsi = a (pointer)
        // n is a positive multiple of 8.

        // Number of 64-bit qwords processed per iteration (8)
        // Loop counter = n / 8
        shr     $3, %rdi                // %rdi = n / 8
        jz      .Lend                   // n must be >= 8, but just in case

.Lloop:
        // Load 8 longs (32 bytes) into ymm0
        vmovdqu (%rsi), %ymm0

        // ======= Sorting network for 8 int64 in %ymm0 =======
        // Rank order in register: r0 (lowest lane) ... r7 (highest lane)

        // Stage A: compare/rank distance 1 (adjacent pairs)
        // Build ymm1 = [r1,r0, r3,r2, r5,r4, r7,r6]
        vpermq  $0xB1, %ymm0, %ymm1     // [r1,r0,r3,r2, r5,r4,r7,r6]
        vpminsq %ymm1, %ymm0, %ymm2     // mins
        vpmaxsq %ymm0, %ymm1, %ymm3     // maxs
        vmovdqa %ymm2, %ymm0
        vpblendd $0xAA, %ymm3, %ymm0, %ymm0  // even = min, odd = max

        // Stage B: compare/rank distance 2
        // Build ymm1 = [r2,r3,r0,r1, r6,r7,r4,r5]
        vpermq  $0x4E, %ymm0, %ymm1
        vpminsq %ymm1, %ymm0, %ymm2
        vpmaxsq %ymm0, %ymm1, %ymm3
        vmovdqa %ymm2, %ymm0
        vpblendd $0xCC, %ymm3, %ymm0, %ymm0  // lower 2 of each 4 = min

        // Stage C: compare/rank distance 4 (cross-lane)
        // Build ymm1 = [r4,r5,r6,r7, r0,r1,r2,r3]
        vpermq  $0x1B, %ymm0, %ymm1
        vpminsq %ymm1, %ymm0, %ymm2
        vpmaxsq %ymm0, %ymm1, %ymm3
        vmovdqa %ymm2, %ymm0
        vpblendd $0xF0, %ymm3, %ymm0, %ymm0  // lower 4 = min, upper 4 = max

        // Stage D: compare/rank distance 2 again
        vpermq  $0x4E, %ymm0, %ymm1     // [r2,r3,r0,r1, r6,r7,r4,r5]
        vpminsq %ymm1, %ymm0, %ymm2
        vpmaxsq %ymm0, %ymm1, %ymm3
        vmovdqa %ymm2, %ymm0
        vpblendd $0xCC, %ymm3, %ymm0, %ymm0

        // Stage E: compare/rank distance 1 again
        vpermq  $0xB1, %ymm0, %ymm1     // [r1,r0,r3,r2, r5,r4,r7,r6]
        vpminsq %ymm1, %ymm0, %ymm2
        vpmaxsq %ymm0, %ymm1, %ymm3
        vmovdqa %ymm2, %ymm0
        vpblendd $0xAA, %ymm3, %ymm0, %ymm0

        // Store sorted 8 longs
        vmovdqu %ymm0, (%rsi)

        add     $32, %rsi
        dec     %rdi
        jnz     .Lloop

.Lend:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
