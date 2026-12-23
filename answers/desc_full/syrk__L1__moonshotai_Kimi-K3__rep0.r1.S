/* syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
 * for 0 <= j <= i < n  (lower triangle of C only)
 *
 * System V AMD64:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C row-major n x n, A row-major n x m, 8-byte doubles.
 */
    .text
    .globl syrk
    .type  syrk, @function
syrk:
    pushq   %rbp
    pushq   %rbx

    xorl    %r8d, %r8d            /* i = 0                    */
    movq    %rcx, %r11            /* r11 = &A[i][0]           */
    movq    %rdx, %rbx            /* rbx = &C[i][0]           */

.Li_loop:
    xorl    %r9d, %r9d            /* j = 0                    */
    movq    %rcx, %rbp            /* rbp = &A[j][0] = A       */

.Lj_loop:
    /* dot product: sum over k of A[i][k] * A[j][k]            */
    movq    %r11, %rax            /* rax = running &A[i][k]   */
    movq    %rsi, %r10            /* r10 = k remaining (m)    */
    vxorpd  %ymm2, %ymm2, %ymm2   /* vector accumulator       */

.Lk_vec:
    cmpq    $4, %r10
    jl      .Lk_reduce
    vmovupd (%rax), %ymm3
    vmovupd (%rbp), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rax
    addq    $32, %rbp
    subq    $4, %r10
    jmp     .Lk_vec

.Lk_reduce:
    /* horizontal sum of ymm2 into xmm2 (lane 0) BEFORE the
     * scalar tail, since vaddsd zeroes ymm bits [255:128]     */
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2   /* xmm2 = partial dot       */

.Lk_rem:
    testq   %r10, %r10
    jz      .Lk_done
    vmovsd  (%rax), %xmm3
    vmulsd  (%rbp), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2   /* scalar accumulate        */
    addq    $8, %rax
    addq    $8, %rbp
    decq    %r10
    jmp     .Lk_rem

.Lk_done:
    /* C[i][j] = beta*C[i][j] + alpha*dot                      */
    vmulsd  %xmm0, %xmm2, %xmm2            /* alpha * dot      */
    vmulsd  (%rbx,%r9,8), %xmm1, %xmm3     /* beta * C[i][j]   */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r9,8)

    incq    %r9
    cmpq    %r8, %r9              /* while (j <= i)           */
    jle     .Lj_loop

    leaq    (%r11,%rsi,8), %r11   /* &A[i+1][0] = &A[i][0] + m */
    leaq    (%rbx,%rdi,8), %rbx   /* &C[i+1][0] = &C[i][0] + n */
    incq    %r8
    cmpq    %rdi, %r8             /* while (i < n)            */
    jl      .Li_loop

    vzeroupper
    popq    %rbx
    popq    %rbp
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
