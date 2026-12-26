    .text
    .globl sort8
    .type sort8, @function

sort8:
    // rdi = n (multiple of 8)
    // rsi = a

    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    shrq    $3, %rdi            // rdi = n/8 groups
    xorl    %ecx, %ecx          // group counter = 0

.Lgroup_loop:
    // Load 8 longs into ymm0
    vmovdqu (%rsi,%rcx,8), %ymm0

    // Bitonic sorting network for 8 elements using AVX2
    // This is a standard 8-element sorting network (optimal 19 comparators).

    // Stage 1: compare-exchange (0,1), (2,3), (4,5), (6,7)
    vpermq $0xD8, %ymm0, %ymm1   // ymm1 = [0,2,1,3,4,6,5,7] (as 64-bit)
    vpminuq %ymm1, %ymm0, %ymm2   // min for each cluster
    vpmaxuq %ymm1, %ymm0, %ymm3   // max for each cluster
    vpermq $0xD8, %ymm2, %ymm4   // [0,1,2,3,4,5,6,7] of mins
    vpermq $0xD8, %ymm3, %ymm5   // [0,1,2,3,4,5,6,7] of maxs
    vpblendd $0xCC, %ymm4, %ymm5, %ymm0  // combine: [min0,min1,max0,max1, ...]

    // Stage 2: compare-exchange (0,2), (1,3), (4,6), (5,7)
    vpermq $0x4E, %ymm0, %ymm1   // [2,3,0,1,6,7,4,5]
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpermq $0x4E, %ymm2, %ymm4
    vpermq $0x4E, %ymm3, %ymm5
    vpblendd $0xCC, %ymm4, %ymm5, %ymm0

    // Stage 3: compare-exchange (0,4), (1,5), (2,6), (3,7)
    vpermq $0x1B, %ymm0, %ymm1   // [4,5,6,7,0,1,2,3]
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpermq $0x1B, %ymm2, %ymm4
    vpermq $0x1B, %ymm3, %ymm5
    vpblendd $0xCC, %ymm4, %ymm5, %ymm0

    // Stage 4: compare-exchange (0,1), (2,3), (4,5), (6,7) again
    vpermq $0xD8, %ymm0, %ymm1
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpermq $0xD8, %ymm2, %ymm4
    vpermq $0xD8, %ymm3, %ymm5
    vpblendd $0xCC, %ymm4, %ymm5, %ymm0

    // Stage 5: compare-exchange (0,2), (1,3), (4,6), (5,7)
    vpermq $0x4E, %ymm0, %ymm1
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpermq $0x4E, %ymm2, %ymm4
    vpermq $0x4E, %ymm3, %ymm5
    vpblendd $0xCC, %ymm4, %ymm5, %ymm0

    // Stage 6: compare-exchange (0,1), (2,3), (4,5), (6,7) final
    vpermq $0xD8, %ymm0, %ymm1
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpermq $0xD8, %ymm2, %ymm4
    vpermq $0xD8, %ymm3, %ymm5
    vpblendd $0xCC, %ymm4, %ymm5, %ymm0

    // Store sorted block
    vmovdqu %ymm0, (%rsi,%rcx,8)

    // Next group
    addq    $1, %rcx
    decq    %rdi
    jnz     .Lgroup_loop

    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    vzeroupper
    ret
    .size sort8, .-sort8
