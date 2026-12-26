/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes y = A^T * (A * x).
 *
 *   rdi = m
 *   rsi = n
 *   rdx = A  (m x n, row-major)
 *   rcx = x  (n elements)
 *   r8  = y  (n elements, output only)
 *   r9  = tmp (m elements, scratch)
 *
 * Register use after the prologue:
 *   rdi = m (outer-loop bound, both phases)
 *   rsi = vector byte limit = n*8 - 32 (signed; may be negative if n < 4)
 *   rdx = A row cursor (advanced by the row stride once per row)
 *   rcx = x base (unchanged)
 *   r8  = y base (unchanged)
 *   r9  = tmp cursor (walked forward, reset from r12 for phase 2)
 *   rbx = A base (saved copy, callee-saved)
 *   r12 = tmp base (saved copy, callee-saved)
 *   rax = row index i
 *   r10 = in-row byte offset j*8
 *   r11 = row byte stride = n*8
 *
 *   ymm0 = phase-1 dot accumulator / zero register for the y-zero pass
 *   ymm1 = A loads / arithmetic scratch
 *   ymm2 = x loads (phase 1) / broadcast tmp[i] (phase 2)
 *   ymm3 = y loads (phase 2)
 *
 * Only VEX-encoded AVX instructions are used (AVX2 permitted, AVX-512
 * not used, no FMA). All packed memory accesses use unaligned forms.
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %r12

    leaq    (,%rsi,8), %r11     /* r11 = n * 8 (row byte stride) */
    leaq    -32(%r11), %rsi     /* rsi = n*8 - 32 (signed vector limit) */
    movq    %rdx, %rbx          /* rbx = A base */
    movq    %r9, %r12           /* r12 = tmp base */

    /* ---------------- Phase 1: tmp[i] = dot(A row i, x) ---------------- */
    xorl    %eax, %eax          /* i = 0 */
.Lp1_outer:
    cmpq    %rdi, %rax
    jae     .Lp1_done
    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0 */
    xorl    %r10d, %r10d        /* j*8 = 0 */
.Lp1_vec:                       /* while (r10 <= n*8-32), signed compare */
    cmpq    %rsi, %r10
    jg      .Lp1_red
    vmovupd (%rdx,%r10), %ymm1  /* A[i][j..j+3] */
    vmovupd (%rcx,%r10), %ymm2  /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r10
    jmp     .Lp1_vec
.Lp1_red:                       /* horizontal sum of ymm0 into xmm0 low */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lp1_tail:                      /* scalar remainder: while (r10 < n*8) */
    cmpq    %r11, %r10
    jae     .Lp1_store
    vmovsd  (%rdx,%r10), %xmm1
    vmovsd  (%rcx,%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r10
    jmp     .Lp1_tail
.Lp1_store:
    vmovsd  %xmm0, (%r9)        /* tmp[i] = dot product */
    addq    $8, %r9             /* advance tmp cursor */
    addq    %r11, %rdx          /* advance A row cursor */
    incq    %rax
    jmp     .Lp1_outer
.Lp1_done:

    /* ---------------- Phase 2a: y[0..n) = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lp2z_vec:
    cmpq    %rsi, %r10
    jg      .Lp2z_tail
    vmovupd %ymm0, (%r8,%r10)
    addq    $32, %r10
    jmp     .Lp2z_vec
.Lp2z_tail:
    cmpq    %r11, %r10
    jae     .Lp2b_init
    vmovsd  %xmm0, (%r8,%r10)
    addq    $8, %r10
    jmp     .Lp2z_tail
.Lp2b_init:

    /* ------------- Phase 2b: y[j] += A[i][j] * tmp[i] ------------- */
    movq    %rbx, %rdx          /* reset A row cursor */
    movq    %r12, %r9           /* reset tmp cursor */
    xorl    %eax, %eax          /* i = 0 */
.Lp2b_outer:
    cmpq    %rdi, %rax
    jae     .Ldone
    vbroadcastsd (%r9), %ymm2   /* all four lanes = tmp[i] */
    xorl    %r10d, %r10d
.Lp2b_vec:
    cmpq    %rsi, %r10
    jg      .Lp2b_tail
    vmovupd (%rdx,%r10), %ymm1  /* A[i][j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1 /* * tmp[i] */
    vmovupd (%r8,%r10), %ymm3   /* y[j..j+3] */
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10)   /* store back */
    addq    $32, %r10
    jmp     .Lp2b_vec
.Lp2b_tail:
    cmpq    %r11, %r10
    jae     .Lp2b_next
    vmovsd  (%rdx,%r10), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1 /* xmm2 low lane = tmp[i] */
    vmovsd  (%r8,%r10), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10)
    addq    $8, %r10
    jmp     .Lp2b_tail
.Lp2b_next:
    addq    $8, %r9             /* advance tmp cursor */
    addq    %r11, %rdx          /* advance A row cursor */
    incq    %rax
    jmp     .Lp2b_outer

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
