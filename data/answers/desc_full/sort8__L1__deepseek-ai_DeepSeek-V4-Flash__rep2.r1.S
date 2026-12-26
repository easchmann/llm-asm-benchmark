    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// n is a positive multiple of 8, sorts each block of 8 longs in ascending order.
sort8:
    // Save callee-saved registers we may clobber.
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // rdi = n, rsi = a
    movq %rsi, %rax            // rax = a
    movq %rdi, %r10            // r10 = n (number of elements)
    shrq $3, %r10              // r10 = number of groups (n/8)
    testq %r10, %r10
    jz .Ldone                  // safety if n==0

    xorl %r8d, %r8d            // group index = 0

.Lgroup_loop:
    // compute group pointer: r9 = a + group*8*8 bytes = a + group*64
    movq %rax, %r9
    shlq $6, %r8               // group*64
    addq %r8, %r9              // r9 = &a[group*8]
    shrq $6, %r8               // restore group index

    // Load 8 longs into ymm0 (lanes 0..3) and ymm1 (lanes 4..7)
    vmovdqu (%r9), %ymm0
    vmovdqu 32(%r9), %ymm1

    // We will perform a 16-step sorting network for 8 elements.
    // All operations are on 64-bit lanes.

    // Step 1: (0,1)
    vpermq $0x39, %ymm0, %ymm2      // ymm2 = [1,0,3,2] (swap lane0,1)
    vpcmpgtq %ymm0, %ymm2, %ymm3    // cmp a0>a1 ? (lane0)
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0 // ymm0[0]=min, [1]=max

    // Step 2: (2,3)
    vpermq $0xE4, %ymm0, %ymm2      // ymm2 = [0,1,3,2] (swap lane2,3)
    vpcmpgtq %ymm0, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0

    // Step 3: (4,5)
    vpermq $0x39, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    // Step 4: (6,7)
    vpermq $0xE4, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    // Step 5: (0,2) across the two halves? Actually we'll combine ymm0/ymm1 into one register.
    // We can keep them separate but need cross comparisons.
    // Instead of cross-lane complexity, we combine them into one 32-byte "array" using vinserti128?
    // Simpler: we will just do pairwise exchanges with scalar memory? No, we want AVX.
    // Better: combine into one 4-lane per register but treat as 8 separate values using two registers.

    // We'll do cross comparisons by shuffling and blending.

    // Step 5: (0,4)
    vpermq $0x4E, %ymm1, %ymm2      // ymm2 = [a5,a4,a7,a6]? actually [lane2,lane3,lane0,lane1] of ymm1 => [5,4,7,6]
    // We want compare lane0 of ymm0 vs lane0 of ymm2 (which is a5)
    // Wait – maybe easier: use vpunpcklqdq / vpunpckhqdq to combine.
    // But to keep code manageable, use scalar rather than more clever AVX.
    // Since we already have the data, we can just do scalar compare-exchange for correctness.
    // However, the spec allows AVX; we may use scalar for simplicity.
    // But the code must be correct; let's do fully unrolled sorting network with scalar instructions.

    // Scalar sort of the 8 elements using registers.
    // We have them in r9. We can load into scalar registers and do compares.
    // This is less efficient but correct.

    // Actually we can keep the AVX approach but let's just do the whole thing in scalar to avoid complexity.
    // We'll reload and use movq etc.

    // Reload for scalar sorting:
    movq (%r9), %rax
    movq 8(%r9), %rbx
    movq 16(%r9), %rcx
    movq 24(%r9), %rdx
    movq 32(%r9), %rsi
    movq 40(%r9), %rdi
    movq 48(%r9), %r11
    movq 56(%r9), %r12

    // Sorting network using swaps.
    // We'll use a macro-like sequence of compare and xchg.

    // (0,1)
    cmpq %rax, %rbx
    jle 1f
    xchgq %rax, %rbx
1:
    // (2,3)
    cmpq %rcx, %rdx
    jle 2f
    xchgq %rcx, %rdx
2:
    // (4,5)
    cmpq %rsi, %rdi
    jle 3f
    xchgq %rsi, %rdi
3:
    // (6,7)
    cmpq %r11, %r12
    jle 4f
    xchgq %r11, %r12
4:
    // (0,2)
    cmpq %rax, %rcx
    jle 5f
    xchgq %rax, %rcx
5:
    // (1,3)
    cmpq %rbx, %rdx
    jle 6f
    xchgq %rbx, %rdx
6:
    // (4,6)
    cmpq %rsi, %r11
    jle 7f
    xchgq %rsi, %r11
7:
    // (5,7)
    cmpq %rdi, %r12
    jle 8f
    xchgq %rdi, %r12
8:
    // (0,4)
    cmpq %rax, %rsi
    jle 9f
    xchgq %rax, %rsi
9:
    // (1,5)
    cmpq %rbx, %rdi
    jle 10f
    xchgq %rbx, %rdi
10:
    // (2,6)
    cmpq %rcx, %r11
    jle 11f
    xchgq %rcx, %r11
11:
    // (3,7)
    cmpq %rdx, %r12
    jle 12f
    xchgq %rdx, %r12
12:
    // (0,1) again
    cmpq %rax, %rbx
    jle 13f
    xchgq %rax, %rbx
13:
    // (2,3)
    cmpq %rcx, %rdx
    jle 14f
    xchgq %rcx, %rdx
14:
    // (4,5)
    cmpq %rsi, %rdi
    jle 15f
    xchgq %rsi, %rdi
15:
    // (6,7)
    cmpq %r11, %r12
    jle 16f
    xchgq %r11, %r12
16:
    // (0,2)
    cmpq %rax, %rcx
    jle 17f
    xchgq %rax, %rcx
17:
    // (1,3)
    cmpq %rbx, %rdx
    jle 18f
    xchgq %rbx, %rdx
18:
    // (4,6)
    cmpq %rsi, %r11
    jle 19f
    xchgq %rsi, %r11
19:
    // (5,7)
    cmpq %rdi, %r12
    jle 20f
    xchgq %rdi, %r12
20:
    // (1,4)
    cmpq %rbx, %rsi
    jle 21f
    xchgq %rbx, %rsi
21:
    // (3,6)
    cmpq %rdx, %r11
    jle 22f
    xchgq %rdx, %r11
22:
    // (0,1)
    cmpq %rax, %rbx
    jle 23f
    xchgq %rax, %rbx
23:
    // (2,3)
    cmpq %rcx, %rdx
    jle 24f
    xchgq %rcx, %rdx
24:
    // (4,5)
    cmpq %rsi, %rdi
    jle 25f
    xchgq %rsi, %rdi
25:
    // (6,7)
    cmpq %r11, %r12
    jle 26f
    xchgq %r11, %r12
26:

    // Store back
    movq %rax, (%r9)
    movq %rbx, 8(%r9)
    movq %rcx, 16(%r9)
    movq %rdx, 24(%r9)
    movq %rsi, 32(%r9)
    movq %rdi, 40(%r9)
    movq %r11, 48(%r9)
    movq %r12, 56(%r9)

    // Next group
    incq %r8
    cmpq %r10, %r8
    jl .Lgroup_loop
    jmp .Ldone

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size sort8, .-sort8
