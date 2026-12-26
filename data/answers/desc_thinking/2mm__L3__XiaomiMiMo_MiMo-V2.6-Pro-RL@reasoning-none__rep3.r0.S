/*
 * mm2:
 *   tmp = alpha * (A * B);        // ni x nk  *  nk x nj  ->  ni x nj
 *   D   = beta * D + tmp * C;     // ni x nj  *  nj x nl  ->  ni x nl
 *
 * All matrices are row-major.  tmp is scratch only.
 *
 * Calling convention:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl,
 *   xmm0 = alpha, xmm1 = beta,
 *   stack: tmp, A, B, C, D
 */

    .text
    .globl mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $48, %rsp                   /* local frame for the arguments */

    movq    %rdi, 0(%rsp)               /* ni  */
    movq    %rsi, 8(%rsp)               /* nj  */
    movq    %rdx, 16(%rsp)              /* nk  */
    movq    %rcx, 24(%rsp)              /* nl  */
    movsd   %xmm0, 32(%rsp)             /* alpha */
    movsd   %xmm1, 40(%rsp)             /* beta  */

    /* incoming stack arguments:
     *   ret  at 56(%rsp)   ->  6 pushes + 48 bytes of locals + 8 ret addr
     *   tmp  at 104(%rsp)
     *   A    at 112(%rsp)
     *   B    at 120(%rsp)
     *   C    at 128(%rsp)
     *   D    at 136(%rsp)
     */
    movq    104(%rsp), %r15             /* tmp */
    movq    112(%rsp), %r14             /* A   */
    movq    120(%rsp), %r13             /* B   */
    movq    128(%rsp), %r12             /* C   */
    movq    136(%rsp), %rbp             /* D   */

    /*
     * The parameter registers still hold ni,nj,nk,nl but we also keep
     * copies on the stack (0,8,16,24) so that all registers can be reused
     * as loop temporaries.   r12..r15, rbp, rbx are callee-saved pointers.
     */

    /* ==================== Phase 1 ====================
     *   for each i:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
     */
    xorq    %rbx, %rbx                  /* i = 0 */
.Li1:
    movq    0(%rsp), %rax
    cmpq    %rbx, %rax                  /* ni - i */
    jle     .Li1_end

    /* rdi = &tmp[i][0] */
    movq    %rbx, %rax
    imulq   8(%rsp), %rax
    leaq    (%r15,%rax,8), %rdi

    /* r8 = &A[i][0] */
    movq    %rbx, %rax
    imulq   16(%rsp), %rax
    leaq    (%r14,%rax,8), %r8

    /* zero out tmp[i][*] */
    movq    8(%rsp), %rcx               /* nj */
    movq    %rcx, %rsi
    andq    $-4, %rsi                   /* count rounded down to multiple of 4 */
    vxorps  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %rsi, %rsi
    jz      .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lz_vec
.Lz_tail:
    cmpq    %rcx, %rsi                  /* nj - vec_count */
    jge     .Lz_done
.Lz_s:
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lz_s
.Lz_done:

    xorq    %r9, %r9                    /* k = 0 */
.Lk1:
    movq    16(%rsp), %rax              /* nk */
    cmpq    %r9, %rax
    jle     .Lk1_end

    /* scaled = A[i][k] * alpha, broadcast to ymm */
    vmovsd  (%r8,%r9,8), %xmm0
    vmulsd  32(%rsp), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* r10 = &B[k][0] */
    movq    %r9, %rax
    imulq   8(%rsp), %rax
    leaq    (%r13,%rax,8), %r10

    movq    8(%rsp), %rcx               /* nj */
    movq    %rcx, %rsi
    andq    $-4, %rsi
    xorq    %rax, %rax
    testq   %rsi, %rsi
    jz      .Lk1_tail
.Lk1_vec:
    vmovupd (%r10,%rax,8), %ymm1        /* B[k][0..3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lk1_vec
.Lk1_tail:
    cmpq    %rcx, %rsi
    jge     .Lk1_done
.Lk1_s:
    vmovsd  (%r10,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi,%rsi,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rsi,8)
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lk1_s
.Lk1_done:
    incq    %r9
    jmp     .Lk1
.Lk1_end:
    incq    %rbx
    jmp     .Li1
.Li1_end:

    /* ==================== Phase 2 ====================
     *   for each i:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
     */
    vbroadcastsd 40(%rsp), %ymm5        /* beta broadcast */

    xorq    %rbx, %rbx                  /* i = 0 */
.Li2:
    movq    0(%rsp), %rax
    cmpq    %rbx, %rax                  /* ni - i */
    jle     .Li2_end

    /* rdi = &D[i][0] */
    movq    %rbx, %rax
    imulq   24(%rsp), %rax
    leaq    (%rbp,%rax,8), %rdi

    /* r8 = &tmp[i][0] */
    movq    %rbx, %rax
    imulq   8(%rsp), %rax
    leaq    (%r15,%rax,8), %r8

    /* D[i][*] *= beta */
    movq    24(%rsp), %rcx              /* nl */
    movq    %rcx, %rsi
    andq    $-4, %rsi
    xorq    %rax, %rax
    testq   %rsi, %rsi
    jz      .Lsc_tail
.Lsc_vec:
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lsc_vec
.Lsc_tail:
    cmpq    %rcx, %rsi
    jge     .Lsc_done
.Lsc_s:
    vmovsd  (%rdi,%rsi,8), %xmm1
    vmulsd  40(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rsi,8)
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lsc_s
.Lsc_done:

    xorq    %r9, %r9                    /* j = 0 */
.Lj2:
    movq    8(%rsp), %rax
    cmpq    %r9, %rax                   /* nj - j */
    jle     .Lj2_end

    /* v = tmp[i][j], broadcast */
    vmovsd  (%r8,%r9,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* r10 = &C[j][0] */
    movq    %r9, %rax
    imulq   24(%rsp), %rax
    leaq    (%r12,%rax,8), %r10

    movq    24(%rsp), %rcx              /* nl */
    movq    %rcx, %rsi
    andq    $-4, %rsi
    xorq    %rax, %rax
    testq   %rsi, %rsi
    jz      .Lj2_tail
.Lj2_vec:
    vmovupd (%r10,%rax,8), %ymm1        /* C[j][0..3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rsi, %rax
    jl      .Lj2_vec
.Lj2_tail:
    cmpq    %rcx, %rsi
    jge     .Lj2_done
.Lj2_s:
    vmovsd  (%r10,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi,%rsi,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rsi,8)
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lj2_s
.Lj2_done:
    incq    %r9
    jmp     .Lj2
.Lj2_end:
    incq    %rbx
    jmp     .Li2
.Li2_end:

    vzeroupper

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
