    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: m=rdi, n=rsi, alpha=xmm0, A=rdx, B=rcx. */
    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    movq    %rdx, %r14              /* r14 = A */
    movq    %rcx, %r15              /* r15 = B */

    leaq    0(,%r12,8), %r11        /* r11 = A row stride in bytes */
    leaq    0(,%r13,8), %rdi        /* rdi = B row stride in bytes */

    /* Replicate alpha into all four lanes of ymm15. */
    vmovddup %xmm0, %xmm15
    vinsertf128 $1, %xmm15, %ymm15, %ymm15

    movq    %r15, %rbp              /* rbp = &B[i,0] */
    xorl    %ebx, %ebx              /* rbx = i = 0 */

    /*
     * Before processing row i, rows below i are still unmodified, while
     * rows above i are no longer needed.  Thus each row can be formed in
     * place:
     *
     *   B[i,:] = alpha * (B[i,:] +
     *             sum_{k=i+1}^{m-1} A[k,i] * B[k,:]).
     */
.Lrow_loop:
    movq    %r12, %r8
    subq    %rbx, %r8
    decq    %r8                     /* number of k terms: m-i-1 */
    jz      .Lscale_row

    /* r9 = &A[i+1,i], r10 = &B[i+1,0]. */
    leaq    1(%rbx), %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %r9
    leaq    (%rbp,%rdi), %r10

.Lk_loop:
    vbroadcastsd (%r9), %ymm14      /* A[k,i] */

    movq    %rbp, %rdx              /* output row cursor */
    movq    %r10, %rcx              /* B[k,:] cursor */
    movq    %r13, %rax              /* columns remaining */

    cmpq    $4, %rax
    jb      .Lacc_tail_check

.Lacc_vector_loop:
    vmovupd (%rdx), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lacc_vector_loop

.Lacc_tail_check:
    testq   %rax, %rax
    jz      .Lacc_next_k

.Lacc_scalar_loop:
    vmovsd  (%rdx), %xmm0
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rax
    jnz     .Lacc_scalar_loop

.Lacc_next_k:
    addq    %r11, %r9               /* next row of A, same column */
    addq    %rdi, %r10              /* next row of B */
    decq    %r8
    jnz     .Lk_loop

.Lscale_row:
    movq    %rbp, %rdx
    movq    %r13, %rax

    cmpq    $4, %rax
    jb      .Lscale_tail_check

.Lscale_vector_loop:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lscale_vector_loop

.Lscale_tail_check:
    testq   %rax, %rax
    jz      .Lrow_done

.Lscale_scalar_loop:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    addq    $8, %rdx
    decq    %rax
    jnz     .Lscale_scalar_loop

.Lrow_done:
    addq    %rdi, %rbp
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
