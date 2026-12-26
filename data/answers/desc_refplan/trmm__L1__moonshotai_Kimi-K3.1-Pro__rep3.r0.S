    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    /* ymm0 = [alpha, alpha, alpha, alpha]; xmm0 still holds alpha. */
    vbroadcastsd %xmm0, %ymm0

    /* r12 = n rounded down to a multiple of four. */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* r8 = &B[0][0], rcx = row stride of B in bytes. */
    movq    %rcx, %r8
    movq    %rsi, %rcx
    salq    $3, %rcx

    /*
     * At the start of row i, rdx = &A[i+1][i].
     * This pointer is only dereferenced when i+1 < m.
     */
    leaq    (%rdx,%rdi,8), %rdx
    xorl    %r9d, %r9d                 /* i = 0 */

.Lrow_loop:
    leaq    1(%r9), %r11               /* k = i + 1 */
    cmpq    %rdi, %r11
    jge     .Lscale_row

    leaq    (%r8,%rcx), %r10           /* &B[k][0] */
    movq    %rdx, %rax                 /* &A[k][i] */

.Lk_loop:
    vbroadcastsd (%rax), %ymm2          /* A[k][i] */
    xorl    %ebx, %ebx                 /* j = 0 */

    testq   %r12, %r12
    je      .Lk_scalar_test

.Lk_vector_loop:
    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lk_vector_loop

.Lk_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

.Lk_scalar_loop:
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r8,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lk_scalar_loop

.Lnext_k:
    leaq    (%rax,%rdi,8), %rax        /* advance by one A row */
    addq    %rcx, %r10                 /* advance by one B row */
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop

.Lscale_row:
    xorl    %ebx, %ebx
    testq   %r12, %r12
    je      .Lscale_scalar_test

.Lscale_vector_loop:
    vmulpd  (%r8,%rbx,8), %ymm0, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lscale_vector_loop

.Lscale_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lnext_row

.Lscale_scalar_loop:
    vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscale_scalar_loop

.Lnext_row:
    incq    %r9
    addq    %rcx, %r8

    /* &A[i+1][i] -> &A[i+2][i+1], a difference of m+1 elements. */
    leaq    1(%rdi), %rax
    salq    $3, %rax
    addq    %rax, %rdx

    cmpq    %rdi, %r9
    jl      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
