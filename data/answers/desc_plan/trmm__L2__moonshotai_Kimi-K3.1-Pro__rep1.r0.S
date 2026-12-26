    .text
    .globl trmm
    .type trmm, @function
trmm:
    /* Save callee-saved registers. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Byte strides and vectorized column count. */
    movq    %rdi, %rbx              /* rbx = 8*m */
    salq    $3, %rbx
    movq    %rsi, %rbp              /* rbp = 8*n */
    salq    $3, %rbp
    movq    %rsi, %r15              /* r15 = n rounded down to a multiple of 4 */
    andq    $-4, %r15

    movq    %rcx, %r12              /* r12 = &B[i,0] */
    xorl    %r8d, %r8d              /* i = 0 */

    /* Replicate alpha into all four lanes of ymm0. */
    vpermilpd $0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

.Louter_row:
    leaq    1(%r8), %r9             /* k = i + 1 */
    cmpq    %rdi, %r9
    jge     .Lscale_row             /* No strictly lower coefficients for this row. */

    /* r13 = &A[i+1,i], r14 = &B[i+1,0]. */
    movq    %r9, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %r13
    leaq    (%r12,%rbp), %r14

.Laccumulate_k:
    vbroadcastsd (%r13), %ymm1      /* A[k,i] in every lane */
    xorl    %r10d, %r10d            /* j = 0 */

.Laccumulate_vector:
    cmpq    %r15, %r10
    jae     .Laccumulate_scalar

    vmovupd (%r12,%r10,8), %ymm2
    vmovupd (%r14,%r10,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r10,8)

    addq    $4, %r10
    jmp     .Laccumulate_vector

.Laccumulate_scalar:
    cmpq    %rsi, %r10
    jae     .Lnext_k

    vmovsd  (%r12,%r10,8), %xmm2
    vmovsd  (%r14,%r10,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r10,8)

    incq    %r10
    jmp     .Laccumulate_scalar

.Lnext_k:
    addq    %rbx, %r13              /* &A[k+1,i] */
    addq    %rbp, %r14              /* &B[k+1,0] */
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Laccumulate_k

.Lscale_row:
    xorl    %r10d, %r10d            /* j = 0 */

.Lscale_vector:
    cmpq    %r15, %r10
    jae     .Lscale_scalar

    vmovupd (%r12,%r10,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r10,8)

    addq    $4, %r10
    jmp     .Lscale_vector

.Lscale_scalar:
    cmpq    %rsi, %r10
    jae     .Lnext_row

    vmovsd  (%r12,%r10,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r10,8)

    incq    %r10
    jmp     .Lscale_scalar

.Lnext_row:
    addq    %rbp, %r12              /* Advance to B[i+1,0]. */
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
