    .text
    .globl popcount
    .type popcount, @function

/* Constants for bit manipulation */
    .section .rodata
    .align 32
mask1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
mask2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
mask3:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .text

popcount:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    /* rdi = n, rsi = a, rdx = counts */
    movq %rdi, %r12          /* r12 = n (original) */
    movq %rsi, %r8           /* r8 = a pointer (current) */
    movq %rdx, %r9           /* r9 = counts pointer (current) */

    /* Check if we can do a vector loop (n >= 4) */
    cmpq $4, %rdi
    jl .Lscalar_only

    /* Vector loop setup */
    movq %rdi, %rax
    shrq $2, %rax            /* rax = n / 4 (number of vector iterations) */
    movq %rax, %r13          /* r13 = vector count */
    xorl %r14d, %r14d        /* r14 = loop counter (0-based) */

    /* Load masks into ymm registers (outside loop) */
    vmovdqa mask1(%rip), %ymm4
    vmovdqa mask2(%rip), %ymm5
    vmovdqa mask3(%rip), %ymm6
    vpxor %ymm7, %ymm7, %ymm7   /* ymm7 = 0 */

.Lvector_loop:
    /* Load 4 x 64-bit elements from a */
    vmovdqu (%r8,%r14,8), %ymm0   /* load a[i..i+3] */

    /* Compute popcount for each 64-bit lane */
    /* Step 1: (x & mask1) + ((x >> 1) & mask1) */
    vpand %ymm0, %ymm4, %ymm1
    vpsrlq $1, %ymm0, %ymm2
    vpand %ymm2, %ymm4, %ymm2
    vpaddq %ymm1, %ymm2, %ymm0

    /* Step 2: (x & mask2) + ((x >> 2) & mask2) */
    vpand %ymm0, %ymm5, %ymm1
    vpsrlq $2, %ymm0, %ymm2
    vpand %ymm2, %ymm5, %ymm2
    vpaddq %ymm1, %ymm2, %ymm0

    /* Step 3: (x & mask3) + ((x >> 4) & mask3) */
    vpand %ymm0, %ymm6, %ymm1
    vpsrlq $4, %ymm0, %ymm2
    vpand %ymm2, %ymm6, %ymm2
    vpaddq %ymm1, %ymm2, %ymm0

    /* Now each byte has popcount, sum bytes within each 64-bit lane */
    vpsadbw %ymm7, %ymm0, %ymm0   /* horizontal sum within 64-bit lanes */

    /* Store results to counts */
    vmovdqu %ymm0, (%r9,%r14,8)

    /* Increment loop counter and check */
    addq $4, %r14
    decq %r13
    jnz .Lvector_loop

    /* Update pointers for remainder */
    leaq (%r8,%r14,8), %r8
    leaq (%r9,%r14,8), %r9

    /* Compute remainder */
    movq %r12, %rax
    andq $3, %rax            /* rax = n % 4 */
    je .Ldone

    /* Scalar remainder processing */
    movq %rax, %r13          /* r13 = remainder count */
    xorl %r14d, %r14d        /* r14 = offset counter */

.Lscalar_remainder:
    /* Check if any remainder left */
    testq %r13, %r13
    jz .Ldone

    /* Load one 64-bit element */
    movq (%r8,%r14,8), %rcx

    /* Compute popcount using scalar popcnt instruction */
    popcntq %rcx, %rcx

    /* Store to counts */
    movq %rcx, (%r9,%r14,8)

    /* Increment counters */
    incq %r14
    decq %r13
    jmp .Lscalar_remainder

.Lscalar_only:
    /* Handle case n < 4 directly */
    xorl %r14d, %r14d        /* r14 = offset counter */
    movq %r12, %r13          /* r13 = n */

.Lscalar_loop:
    testq %r13, %r13
    jz .Ldone

    movq (%r8,%r14,8), %rcx
    popcntq %rcx, %rcx
    movq %rcx, (%r9,%r14,8)

    incq %r14
    decq %r13
    jmp .Lscalar_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size popcount, .-popcount
