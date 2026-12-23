    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, %r12          /* ni */
    movq    %rsi, %r13          /* nj */
    movq    %rdx, %r14          /* nk */
    movsd   %xmm0, %xmm8        /* alpha */
    movsd   %xmm1, %xmm9        /* beta */
    movq    %rcx, %r15          /* C */
    movq    %r8, %rbx           /* A */
    movq    %r9, %rcx           /* B */

    /* Loop over i */
    xorq    %rdi, %rdi          /* i = 0 */
.Li_loop:
    cmpq    %r12, %rdi
    jge     .Ldone

    /* Compute C_row = C + i*nj*8 */
    movq    %r15, %rsi
    movq    %rdi, %rax
    imulq   %r13, %rax          /* i*nj */
    shlq    $3, %rax            /* *8 */
    addq    %rax, %rsi          /* C_row */

    /* Compute A_row = A + i*nk*8 */
    movq    %rbx, %rdx
    movq    %rdi, %rax
    imulq   %r14, %rax          /* i*nk */
    shlq    $3, %rax            /* *8 */
    addq    %rax, %rdx          /* A_row */

    /* Loop over j */
    xorq    %r8, %r8            /* j = 0 */
.Lj_loop:
    cmpq    %r13, %r8
    jge     .Li_next

    /* Initialize accumulator to 0 */
    vxorpd  %ymm12, %ymm12, %ymm12

    /* Loop over k with 4-wide vectorization */
    xorq    %r9, %r9            /* k = 0 */
    movq    %r14, %r10
    andq    $-4, %r10           /* k_vec_end = nk & ~3 */

.Lk_vec_loop:
    cmpq    %r10, %r9
    jge     .Lk_scalar_loop

    /* Load 4 A values: A_row[k..k+3] */
    vmovupd (%rdx,%r9,8), %ymm0

    /* Load 4 B values: B[(k..k+3)*nj + j] */
    /* First B value */
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    vmovsd  (%rcx,%rax), %xmm1
    vinsertf128 $0, %xmm1, %ymm12, %ymm1

    /* Second B value */
    leaq    1(%r9), %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    vmovsd  (%rcx,%rax), %xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1

    /* Third B value */
    leaq    2(%r9), %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    vmovsd  (%rcx,%rax), %xmm2
    vperm2f128 $0x20, %ymm1, %ymm1, %ymm2
    vperm2f128 $0x20, %ymm1, %ymm1, %ymm3
    vpblendd $0x08, %xmm2, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm1, %ymm3

    /* Fourth B value */
    leaq    3(%r9), %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    vmovsd  (%rcx,%rax), %xmm2
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm2
    vperm2f128 $0x31, %ymm1, %ymm1, %ymm4
    vpblendd $0x08, %xmm2, %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm3, %ymm1

    /* FMA: acc += A * B */
    vfmadd231pd %ymm0, %ymm1, %ymm12

    addq    $4, %r9
    jmp     .Lk_vec_loop

.Lk_scalar_loop:
    cmpq    %r14, %r9
    jge     .Lcompute_result

    /* Scalar for remaining k values */
    movsd   (%rdx,%r9,8), %xmm0
    movq    %r9, %rax
    imulq   %r13, %rax          /* k*nj */
    addq    %r8, %rax           /* + j */
    shlq    $3, %rax            /* *8 */
    movsd   (%rcx,%rax), %xmm1
    mulsd   %xmm1, %xmm0
    vaddsd  %xmm0, %xmm12, %xmm12
    incq    %r9
    jmp     .Lk_scalar_loop

.Lcompute_result:
    /* Reduce accumulator to scalar */
    vextractf128 $1, %ymm12, %xmm0
    vaddpd  %xmm0, %xmm12, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Compute C_index = j*8 */
    movq    %r8, %rax
    shlq    $3, %rax

    /* Load C[j] */
    movsd   (%rsi,%rax), %xmm1

    /* Compute result = alpha*acc + beta*C[j] */
    mulsd   %xmm8, %xmm0        /* alpha*acc */
    mulsd   %xmm9, %xmm1        /* beta*C[j] */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Store result */
    movsd   %xmm0, (%rsi,%rax)

    /* Increment j */
    incq    %r8
    jmp     .Lj_loop

.Li_next:
    incq    %rdi
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
