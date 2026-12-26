/*
 * atax.S -- x86-64 (GNU as, AT&T syntax), System V AMD64.
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 *   rdi = m    rsi = n    rdx = A    rcx = x    r8 = y    r9 = tmp
 *
 * A: m x n row-major (A[i*n+j]); x,y: n doubles; tmp: m doubles.
 *
 * Computes:
 *      y[j] = 0
 *      tmp[i] = sum_j A[i*n+j] * x[j]
 *      y[j]  += A[i*n+j] * tmp[i]
 *
 * Bugfix vs. previous version:
 *   The old code misused VUNPCKHPD: in AT&T syntax
 *   "vunpckhpd %srcB, %srcA, %dst" produces dst = {srcA[hi], srcB[hi]},
 *   so the old "vunpckhpd %xmm4, %xmm6, %xmm6" put the *old junk* from
 *   xmm6 into the low lane instead of t1 (and likewise for t3 and for the
 *   tmp reduction's lane-1 extraction).  That injected wrong terms into
 *   every y[j].  tmp blocks are now broadcast straight from memory with
 *   vbroadcastsd (AVX, unaligned-safe, no shuffles), and the tmp reduction
 *   ends with a correctly-documented unpckhpd lane-1 extraction.
 *
 *   - Only SSE2/AVX (no AVX-512, no calls, no stack frame).
 *   - tmp[i] uses 4 independent lane accumulators (SIMD reduction order
 *     differs from the sequential C loop by rounding only); each y[j]
 *     accumulates its row contributions in exactly the sequential i
 *     order, block-of-4-rows at a time (left-to-right, i increasing).
 */

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* persistent state:
       rbp = m, r12 = n, rbx = A base, r13 = x, r14 = y, r15 = tmp cursor,
       rsi = 8*n (row byte stride); everything else is scratch          */
    movq    %rdi, %rbp
    movq    %rsi, %r12
    movq    %rdx, %rbx
    movq    %rcx, %r13
    movq    %r8,  %r14
    movq    %r9,  %r15

    movq    %r12, %rsi
    shlq    $3, %rsi                    /* rsi = 8*n */

/* --------------------------- y[0..n-1] = 0 --------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %r10
    movq    %r12, %rax
.Lzero4:
    cmpq    $4, %rax
    jb      .Lzero1
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lzero4
.Lzero1:
    testq   %rax, %rax
    jz      .LzeroEnd
.Lzero1L:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    subq    $1, %rax
    jnz     .Lzero1L
.LzeroEnd:

/* ------------------ tmp[i] = dot(A row i, x) -------------------------
   ymm0..ymm3: four independent 4-lane accumulators (16-wide chunks,
               reused for 8-wide chunks), ymm5: 4-wide tail chunks,
               xmm6: 2-wide tail chunks (lanes 0/1) + scalar tail (lane0).
   r10 = row pointer (ends at next row start), r11 = x pointer.       */
    movq    %rbx, %r10
    movq    %rbp, %rdx                  /* rows remaining */
    testq   %rdx, %rdx
    jz      .Lphase2
.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %xmm6, %xmm6, %xmm6
    movq    %r13, %r11
    movq    %r12, %rdi                  /* j = n */
.Ld16:
    cmpq    $16, %rdi
    jb      .Ld8
    vmovupd   (%r10), %ymm4
    vmulpd    (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r10), %ymm4
    vmulpd  32(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 64(%r10), %ymm4
    vmulpd  64(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 96(%r10), %ymm4
    vmulpd  96(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $128, %r10
    addq    $128, %r11
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Ld16
.Ld8:
    cmpq    $8, %rdi
    jb      .Ld4
    vmovupd   (%r10), %ymm4
    vmulpd    (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r10), %ymm4
    vmulpd  32(%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %r10
    addq    $64, %r11
    subq    $8, %rdi
    cmpq    $8, %rdi
    jae     .Ld8
.Ld4:
    cmpq    $4, %rdi
    jb      .Ld2
    vmovupd (%r10), %ymm4
    vmulpd  (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Ld4
.Ld2:
    cmpq    $2, %rdi
    jb      .Ld1
    vmovupd (%r10), %xmm4
    vmulpd  (%r11), %xmm4, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6
    addq    $16, %r10
    addq    $16, %r11
    subq    $2, %rdi
    cmpq    $2, %rdi
    jae     .Ld2
.Ld1:
    testq   %rdi, %rdi
    jz      .Ldred
.Ld1L:
    vmovsd  (%r10), %xmm4
    vmulsd  (%r11), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    addq    $8, %r10
    addq    $8, %r11
    subq    $1, %rdi
    jnz     .Ld1L
.Ldred:                                 /* horizontal reduction -> tmp[i] */
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm6, %xmm0, %xmm0         /* fold 2-wide/scalar-tail lanes  */
    /* xmm1 = {xmm0 lane1, xmm0 lane1}:  (AT&T src order: SRC2, SRC1, DST) */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* lane0 += lane1  => full sum    */
    vmovsd  %xmm0, (%r15)               /* store tmp[i]                   */
    addq    $8, %r15
    subq    $1, %rdx                    /* r10 already points at next row */
    jnz     .Lrow1

/* ------------------ y[j] += A[i*n+j] * tmp[i] ------------------------
   4-row blocks: pointers to 4 consecutive A rows; tmp[i..i+3] are
   broadcast directly from memory (AVX vbroadcastsd m64,ymm -- no
   register shuffles, alignment-free).  One y load + one y store per
   vector per block.  Final 1..3 rows handled one row at a time.       */
.Lphase2:
    movq    %rbp, %rcx                  /* rows remaining */
    testq   %rcx, %rcx
    jz      .Ldone
.Lblk:
    cmpq    $4, %rcx
    jb      .Lrem

    movq    %rbx, %r10                  /* row i+0 */
    leaq    (%rbx,%rsi), %r11           /* row i+1 */
    leaq    (%rbx,%rsi,2), %r8          /* row i+2 */
    leaq    (%r8,%rsi), %r9             /* row i+3 */

    vbroadcastsd    (%r15), %ymm8       /* tmp[i+0] to all lanes */
    vbroadcastsd   8(%r15), %ymm9       /* tmp[i+1] */
    vbroadcastsd  16(%r15), %ymm10      /* tmp[i+2] */
    vbroadcastsd  24(%r15), %ymm11      /* tmp[i+3] */
    addq    $32, %r15

    movq    %r14, %rdx                  /* y */
    movq    %r12, %rdi                  /* j = n */
.Lb4v:
    cmpq    $4, %rdi
    jb      .Lb42
    vmovupd (%rdx), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm8,  %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm9,  %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0
    vmovupd (%r8),  %ymm1
    vmulpd  %ymm10, %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0
    vmovupd (%r9),  %ymm1
    vmulpd  %ymm11, %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lb4v
.Lb42:
    cmpq    $2, %rdi
    jb      .Lb41
    vmovupd (%rdx), %xmm0
    vmovupd (%r10), %xmm1
    vmulpd  %xmm8,  %xmm1, %xmm1
    vaddpd  %xmm1,  %xmm0, %xmm0
    vmovupd (%r11), %xmm1
    vmulpd  %xmm9,  %xmm1, %xmm1
    vaddpd  %xmm1,  %xmm0, %xmm0
    vmovupd (%r8),  %xmm1
    vmulpd  %xmm10, %xmm1, %xmm1
    vaddpd  %xmm1,  %xmm0, %xmm0
    vmovupd (%r9),  %xmm1
    vmulpd  %xmm11, %xmm1, %xmm1
    vaddpd  %xmm1,  %xmm0, %xmm0
    vmovupd %xmm0, (%rdx)
    addq    $16, %rdx
    addq    $16, %r10
    addq    $16, %r11
    addq    $16, %r8
    addq    $16, %r9
    subq    $2, %rdi
    cmpq    $2, %rdi
    jae     .Lb42
.Lb41:
    testq   %rdi, %rdi
    jz      .Lb4d
.Lb4s:
    vmovsd  (%rdx), %xmm0
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm8,  %xmm1, %xmm1
    vaddsd  %xmm1,  %xmm0, %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm9,  %xmm1, %xmm1
    vaddsd  %xmm1,  %xmm0, %xmm0
    vmovsd  (%r8),  %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1,  %xmm0, %xmm0
    vmovsd  (%r9),  %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vaddsd  %xmm1,  %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %r8
    addq    $8, %r9
    subq    $1, %rdi
    jnz     .Lb4s
.Lb4d:
    addq    %rsi, %rbx                  /* block base += 4 rows */
    addq    %rsi, %rbx
    addq    %rsi, %rbx
    addq    %rsi, %rbx
    subq    $4, %rcx
    jmp     .Lblk

/* last 1..3 rows, one row per iteration */
.Lrem:
    testq   %rcx, %rcx
    jz      .Ldone
.Lrrow:
    movq    %rbx, %r10                  /* current row */
    vbroadcastsd (%r15), %ymm8           /* tmp[i] to all lanes */
    addq    $8, %r15
    movq    %r14, %rdx
    movq    %r12, %rdi
.Lrv:
    cmpq    $4, %rdi
    jb      .Lr2
    vmovupd (%rdx), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %r10
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lrv
.Lr2:
    cmpq    $2, %rdi
    jb      .Lr1
    vmovupd (%rdx), %xmm0
    vmovupd (%r10), %xmm1
    vmulpd  %xmm8, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rdx)
    addq    $16, %rdx
    addq    $16, %r10
    subq    $2, %rdi
    cmpq    $2, %rdi
    jae     .Lr2
.Lr1:
    testq   %rdi, %rdi
    jz      .Lrd
.Lrs:
    vmovsd  (%rdx), %xmm0
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r10
    subq    $1, %rdi
    jnz     .Lrs
.Lrd:
    addq    %rsi, %rbx
    subq    $1, %rcx
    jnz     .Lrrow
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
