/*
 * atax: y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 * A is m x n row-major; x,y length n; tmp length m.
 *
 * Plan:
 *   Pass 1: tmp[i] = dot(row i of A, x)       (A streamed row-major)
 *   Pass 2: zero y, then y += tmp[i] * row i  (A streamed row-major)
 *
 * Vector width: 4 doubles per ymm (AVX1 instructions only).
 * r12 = n rounded down to a multiple of 4 (vector-loop bound).
 * r11 = running pointer into A; advances 32 bytes per vector step and
 *       8 bytes per scalar step, crossing a row in exactly 8*n bytes,
 *       so it lands on the next row start with no multiplies.
 * All loops test the condition before the body (zero-trip safe).
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %r12
    movq    %rsi, %r12
    andq    $-4, %r12               /* r12 = nVec = n & -4 */

    /* ---------------- Pass 1: tmp = A x ---------------- */
    movq    %rdx, %r11              /* r11 = &A[0][0], runs across rows */
    xorl    %r10d, %r10d            /* i = 0 */
.Lp1_outer:
    cmpq    %r10, %rdi              /* i < m ? (unsigned) */
    jbe     .Lp1_done
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0 */
    xorl    %eax, %eax              /* j = 0 */
.Lp1_vec:
    cmpq    %rax, %r12              /* j < nVec ? */
    jbe     .Lp1_reduce
    vmovupd (%rcx,%rax,8), %ymm3    /* x[j..j+3] */
    vmovupd (%r11), %ymm2           /* A[i][j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    addq    $32, %r11
    jmp     .Lp1_vec
.Lp1_reduce:
    vextractf128 $1, %ymm0, %xmm1   /* horizontal sum of 4 lanes */
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* total in xmm0 lane 0 */
.Lp1_tail:
    cmpq    %rax, %rsi              /* j < n ? */
    jbe     .Lp1_store
    vmovsd  (%r11), %xmm2           /* A[i][j] */
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    addq    $8, %r11
    jmp     .Lp1_tail
.Lp1_store:
    vmovsd  %xmm0, (%r9,%r10,8)     /* tmp[i] */
    addq    $1, %r10
    jmp     .Lp1_outer
.Lp1_done:

    /* ---------------- Zero y (contents undefined on entry) ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_vec:
    cmpq    %rax, %r12
    jbe     .Lzero_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rax, %rsi
    jbe     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Lzero_tail
.Lzero_done:

    /* ---------------- Pass 2: y = A^T tmp ---------------- */
    movq    %rdx, %r11              /* reset running pointer to &A[0][0] */
    xorl    %r10d, %r10d            /* i = 0 */
.Lp2_outer:
    cmpq    %r10, %rdi              /* i < m ? */
    jbe     .Lp2_done
    vbroadcastsd (%r9,%r10,8), %ymm1 /* all lanes = tmp[i] */
    xorl    %eax, %eax              /* j = 0 */
.Lp2_vec:
    cmpq    %rax, %r12              /* j < nVec ? */
    jbe     .Lp2_tail
    vmovupd (%r11), %ymm2           /* A[i][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2   /* + y[j..j+3] */
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    addq    $32, %r11
    jmp     .Lp2_vec
.Lp2_tail:
    cmpq    %rax, %rsi              /* j < n ? */
    jbe     .Lp2_next
    vmovsd  (%r11), %xmm2           /* A[i][j] */
    vmulsd  %xmm1, %xmm2, %xmm2     /* * tmp[i] (low lane of ymm1) */
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    addq    $1, %rax
    addq    $8, %r11
    jmp     .Lp2_tail
.Lp2_next:
    addq    $1, %r10
    jmp     .Lp2_outer
.Lp2_done:

    vzeroupper                      /* avoid AVX/SSE transition penalties */
    popq    %r12
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
