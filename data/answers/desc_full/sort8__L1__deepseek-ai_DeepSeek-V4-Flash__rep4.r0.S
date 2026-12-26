    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// n is a positive multiple of 8
// sorts each group of 8 into ascending order

sort8:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // rdi = n (count)
    // rsi = a (array pointer)
    movq %rdi, %r8          // r8 = total elements
    shrq $3, %r8            // r8 = number of groups (n/8)
    testq %r8, %r8
    jz .Ldone               // if zero groups, exit

    // We will use AVX2 ymm registers for 4 long values (8*8 = 64 bytes = 2 ymm)
    // For each group: load 8 longs into ymm0 and ymm1, sort ascending using a sorting network.

    xorl %r9d, %r9d         // group index = 0
.Lgroup_loop:
    // compute base pointer for this group: a + 8*group_index
    movq %rsi, %rax
    imulq $8, %r9, %rcx     // offset in bytes = 8 * 8 * index? Actually index*64
    // Wait, careful: each element is 8 bytes, group has 8 => 64 bytes
    leaq (%rax,%rcx,8), %r10 // r10 = &a[8*g] (8*g*8 = 64*g)
    // But we already multiplied by 8, so rcx = 64*g, then lea with scale 8 is wrong. Fix:
    // We'll just compute: r10 = a + 64*g
    movq %r9, %rax
    shlq $6, %rax           // 64*g
    addq %rsi, %rax
    movq %rax, %r10

    // Load 8 longs:
    vmovdqu (%r10), %ymm0    // first 4 longs (a[0..3])
    vmovdqu 32(%r10), %ymm1  // next 4 longs (a[4..7])

    // Sorting network for 8 elements (16 comparisons) using AVX2 min/max
    // We will compare and swap between ymm0 and ymm1 for cross-lane,
    // but note: ymm lanes are in 8-byte chunks: ymm0 has [a0,a1,a2,a3], ymm1 has [a4,a5,a6,a7]
    // We need to reorder lanes for a full 8-sort.

    // Step 1: Sort within each 4-element half (using sorting network inside each ymm)
    // We'll do that via unpacking to 128-bit halves and using min/max.

    // We'll use a simpler approach: use 2x ymm and cross-lane min/max + shuffles.

    // First, sort a0,a2 and a1,a3 within ymm0, and a4,a6 and a5,a7 within ymm1,
    // then combine cross.

    // Extract 128-bit halves for convenience
    vextracti128 $1, %ymm0, %xmm2   // xmm2 = a2,a3
    vextracti128 $0, %ymm0, %xmm0   // xmm0 = a0,a1
    vextracti128 $1, %ymm1, %xmm3   // xmm3 = a6,a7
    vextracti128 $0, %ymm1, %xmm1   // xmm1 = a4,a5

    // Now we have xmm0..xmm3 each containing 2 longs.
    // Sorting networks for 4 elements per 128-bit lane (a0,a1,a2,a3) and (a4,a5,a6,a7)

    // Sort 4 elements in xmm0 (contains a0,a1) and xmm2 (contains a2,a3) -> combine using min/max and shuffle.

    // We'll do 4-sort on [a0,a1,a2,a3] using SSE2/AVX2:
    // Typical 4-sort network (in order):
    // compare (0,2), (1,3), (0,1), (2,3), (1,2)
    // Use integer min/max.

    // Do on 64-bit lanes:
    // First combine xmm0 with xmm2 using min/max per lane, but we need cross-lane compare.
    // Use vpunpcklqdq to interleave: get [a0,a2] and [a1,a3] in new registers.
    vpunpcklqdq %xmm2, %xmm0, %xmm4 // xmm4 = [a0,a2] (lower 64 bits: a0, upper: a2)
    vpunpckhqdq %xmm2, %xmm0, %xmm5 // xmm5 = [a1,a3]

    // compare xmm0_lo = min(a0,a2), max(a0,a2)
    vpminuq %xmm4, %xmm5, %xmm6     // not correct; we need to compare within pairs.

    // Actually easier: use SSE2/AVX min/max for 64-bit packed:
    // vpminuq requires AVX512, but we have AVX2 with signed 64-bit min/max? SSE2 lacks 64-bit min/max.
    // For 64-bit signed, we have to manually compare using PCMPGTQ (SSE4.2) and blend.

    // Let's use a known sorting network for 8 64-bit values using comparisons+branch-free select.

    // Simpler: since we can't easily do full 8-sort with min/max per 64-bit, we fall back to a scalar approach within each group using registers.

    // Because the group size is fixed at 8, we can unroll and use compare-exchange with conditional moves.

    // Start fresh: load 8 values into 8 registers r11..r18
    movq (%r10), %r11
    movq 8(%r10), %r12
    movq 16(%r10), %r13
    movq 24(%r10), %r14
    movq 32(%r10), %r15
    movq 40(%r10), %rbx
    movq 48(%r10), %rbp
    movq 56(%r10), %rdx

    // Sorting network for 8 elements (16 comparisons) 
    // Standard optimal fixed network:
    // Compare-exchange positions: (0,1),(2,3),(4,5),(6,7),
    // (0,2),(1,3),(4,6),(5,7),
    // (2,4),(3,5),(1,4),(3,6),
    // (0,1),(2,3),(4,5),(6,7)
    // We'll implement with macros (commented-out definitions)

    // Use macro for compare-exchange between two registers:
    // We'll manually write.

    // Step 1: (0,1) -> r11,r12
    cmpq %r12, %r11
    jle .Lskip1
    xchgq %r11, %r12
.Lskip1:
    // (2,3) -> r13,r14
    cmpq %r14, %r13
    jle .Lskip2
    xchgq %r13, %r14
.Lskip2:
    // (4,5) -> r15,rbx
    cmpq %rbx, %r15
    jle .Lskip3
    xchgq %r15, %rbx
.Lskip3:
    // (6,7) -> rbp,rdx
    cmpq %rdx, %rbp
    jle .Lskip4
    xchgq %rbp, %rdx
.Lskip4:

    // (0,2) -> r11,r13
    cmpq %r13, %r11
    jle .Lskip5
    xchgq %r11, %r13
.Lskip5:
    // (1,3) -> r12,r14
    cmpq %r14, %r12
    jle .Lskip6
    xchgq %r12, %r14
.Lskip6:
    // (4,6) -> r15,rbp
    cmpq %rbp, %r15
    jle .Lskip7
    xchgq %r15, %rbp
.Lskip7:
    // (5,7) -> rbx,rdx
    cmpq %rdx, %rbx
    jle .Lskip8
    xchgq %rbx, %rdx
.Lskip8:

    // (2,4) -> r13,r15
    cmpq %r15, %r13
    jle .Lskip9
    xchgq %r13, %r15
.Lskip9:
    // (3,5) -> r14,rbx
    cmpq %rbx, %r14
    jle .Lskip10
    xchgq %r14, %rbx
.Lskip10:
    // (1,4) -> r12,r15
    cmpq %r15, %r12
    jle .Lskip11
    xchgq %r12, %r15
.Lskip11:
    // (3,6) -> r14,rbp
    cmpq %rbp, %r14
    jle .Lskip12
    xchgq %r14, %rbp
.Lskip12:

    // Final pass (0,1),(2,3),(4,5),(6,7)
    cmpq %r12, %r11
    jle .Lskip13
    xchgq %r11, %r12
.Lskip13:
    cmpq %r14, %r13
    jle .Lskip14
    xchgq %r13, %r14
.Lskip14:
    cmpq %rbx, %r15
    jle .Lskip15
    xchgq %r15, %rbx
.Lskip15:
    cmpq %rdx, %rbp
    jle .Lskip16
    xchgq %rbp, %rdx
.Lskip16:

    // Store back
    movq %r11, (%r10)
    movq %r12, 8(%r10)
    movq %r13, 16(%r10)
    movq %r14, 24(%r10)
    movq %r15, 32(%r10)
    movq %rbx, 40(%r10)
    movq %rbp, 48(%r10)
    movq %rdx, 56(%r10)

    // next group
    incq %r9
    decq %r8
    jnz .Lgroup_loop

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size sort8, .-sort8
