    .text
    .globl sort8
sort8:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* r12 = n/8 = number of groups */
    movq %rdi, %r12
    shrq $3, %r12
    testq %r12, %r12
    jz .Ldone

    /* r13 = group index, rsi = base pointer */
    xorl %r13d, %r13d

.Lloop:
    /* rbx = a + r13*64 */
    movq %rsi, %rbx
    leaq (%rbx,%r13,8), %rbx   /* group * 8 (elements) * 8 (bytes) = *64 */
    shlq $3, %rbx               /* now rbx = a + r13*64 */

    /* Load low 4 elements into ymm0, high 4 into ymm1 */
    vmovdqu (%rbx), %ymm0          /* a[0..3] */
    vmovdqu 32(%rbx), %ymm1        /* a[4..7] */

    /* ------------- sort 4 elements in ymm0 ------------- */
    vmovdqa %ymm0, %ymm2
    vpermq $0x39, %ymm0, %ymm3      /* [1,2,3,0] */
    vpcmpgtq %ymm0, %ymm3, %ymm4
    vpblendvb %ymm4, %ymm0, %ymm3, %ymm0
    vpblendvb %ymm4, %ymm3, %ymm2, %ymm2   /* adjusted temp */
    vmovdqa %ymm2, %ymm3
    vpermq $0x4e, %ymm0, %ymm4
    vpcmpgtq %ymm0, %ymm4, %ymm5
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm0
    vpblendvb %ymm5, %ymm4, %ymm3, %ymm3
    vmovdqa %ymm3, %ymm4
    vpermq $0x93, %ymm0, %ymm5
    vpcmpgtq %ymm0, %ymm5, %ymm6
    vpblendvb %ymm6, %ymm0, %ymm5, %ymm0
    vpblendvb %ymm6, %ymm5, %ymm4, %ymm4
    /* ymm0 now sorted (ascending) */

    /* ------------- sort 4 elements in ymm1 ------------- */
    vmovdqa %ymm1, %ymm2
    vpermq $0x39, %ymm1, %ymm3
    vpcmpgtq %ymm1, %ymm3, %ymm4
    vpblendvb %ymm4, %ymm1, %ymm3, %ymm1
    vpblendvb %ymm4, %ymm3, %ymm2, %ymm2
    vmovdqa %ymm2, %ymm3
    vpermq $0x4e, %ymm1, %ymm4
    vpcmpgtq %ymm1, %ymm4, %ymm5
    vpblendvb %ymm5, %ymm1, %ymm4, %ymm1
    vpblendvb %ymm5, %ymm4, %ymm3, %ymm3
    vmovdqa %ymm3, %ymm4
    vpermq $0x93, %ymm1, %ymm5
    vpcmpgtq %ymm1, %ymm5, %ymm6
    vpblendvb %ymm6, %ymm1, %ymm5, %ymm1
    vpblendvb %ymm6, %ymm5, %ymm4, %ymm4
    /* ymm1 now sorted */

    /* ------------- merge two sorted halves into one sorted 8 ------------- */
    /* Step 1: compare ymm0 (low) vs ymm1 (high) elementwise, swap where needed */
    vpcmpgtq %ymm0, %ymm1, %ymm2     /* mask where low > high */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3     /* min values */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4     /* max values */

    /* Step 2: shuffle to get cross-lane comparisons */
    vpermq $0x4e, %ymm3, %ymm5       /* swap low/high 128-bit halves */
    vpcmpgtq %ymm3, %ymm5, %ymm6
    vpblendvb %ymm6, %ymm5, %ymm3, %ymm7     /* partially merged */
    vpblendvb %ymm6, %ymm3, %ymm5, %ymm8

    vpermq $0x1b, %ymm4, %ymm5
    vpcmpgtq %ymm4, %ymm5, %ymm6
    vpblendvb %ymm6, %ymm5, %ymm4, %ymm9
    vpblendvb %ymm6, %ymm4, %ymm5, %ymm10

    /* Step 3: final combine */
    vpminuq %ymm7, %ymm9, %ymm0
    vpmaxuq %ymm7, %ymm9, %ymm3
    vpminuq %ymm8, %ymm10, %ymm1
    vpmaxuq %ymm8, %ymm10, %ymm2

    /* store results back */
    vmovdqu %ymm0, (%rbx)
    vmovdqu %ymm1, 32(%rbx)

    /* advance group counter */
    incq %r13
    cmpq %r12, %r13
    jl .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
