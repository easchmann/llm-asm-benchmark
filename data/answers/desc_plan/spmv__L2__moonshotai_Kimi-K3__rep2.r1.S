/* spmv.S -- CSR sparse matrix-vector product  y = M x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 argument registers at entry:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] = y   (7th arg on stack)
 *
 * Leaf function: no calls, no stack frame, only caller-saved registers.
 * Uses AVX/AVX2 for a 4-wide inner loop; the four x[col[k]] values are
 * fetched with scalar loads and packed with vmovhpd / vinsertf128, so
 * no vgatherdpd (VSIB) form is required. No AVX-512, no FMA.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    /* ---- one-time setup ------------------------------------------ */
    movq    8(%rsp), %rsi           /* rsi = y cursor (ncols is dead)   */
    subq    %rcx, %r8               /* r8 = (val - col) byte delta      */
                                    /* rdi = row countdown = nrows      */

    /* ---- outer loop: one iteration per row ----------------------- */
.Lrow_loop:
    testq   %rdi, %rdi
    je      .Ldone

    movq    8(%rdx), %r10           /* rowptr[i+1]                      */
    leaq    (%rcx,%r10,8), %r10     /* r10 = col end ptr for this row   */
    movq    (%rdx), %rax            /* rowptr[i]                        */
    leaq    (%rcx,%rax,8), %rax     /* rax = col cursor for this row    */
    addq    $8, %rdx                /* advance rowptr cursor            */

    vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator = +0.0        */

    /* ---- vector inner loop: 4 nonzeros per iteration ------------- */
    /* r11 serves as the loop limit (row end - 32) at the test and as */
    /* index scratch in the body, so the limit is recomputed per test */
.Lvec_test:
    leaq    -32(%r10), %r11         /* last legal 32-byte vector start  */
    cmpq    %r11, %rax              /* while at least 32 bytes remain   */
    ja      .Lreduce

    movq     (%rax), %r11           /* j0 = col[k]                      */
    vmovsd   (%r9,%r11,8), %xmm2    /* xmm2[lo] = x[j0]                 */
    movq    8(%rax), %r11           /* j1 = col[k+1]                    */
    vmovhpd  (%r9,%r11,8), %xmm2, %xmm2     /* xmm2[hi] = x[j1]         */
    movq   16(%rax), %r11           /* j2 = col[k+2]                    */
    vmovsd   (%r9,%r11,8), %xmm3    /* xmm3[lo] = x[j2]                 */
    movq   24(%rax), %r11           /* j3 = col[k+3]                    */
    vmovhpd  (%r9,%r11,8), %xmm3, %xmm3     /* xmm3[hi] = x[j3]         */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* ymm2 = x[j0..j3]         */
    vmovupd  (%rax,%r8), %ymm4      /* val[k..k+3] via col+delta        */
    vmulpd   %ymm4, %ymm2, %ymm2
    vaddpd   %ymm2, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .Lvec_test

    /* ---- horizontal reduction: ymm0 -> scalar in xmm0 ------------ */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* two partial sums remain          */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* one scalar total in xmm0         */

    /* ---- scalar tail: 0..3 leftover nonzeros --------------------- */
.Ltail_test:
    cmpq    %r10, %rax              /* while cursor < row end           */
    jae     .Lstore

    movq    (%rax), %r11            /* j = col[k]                       */
    vmovsd  (%r9,%r11,8), %xmm2     /* x[j]                             */
    vmulsd  (%rax,%r8), %xmm2, %xmm2/* x[j] * val[k]                    */
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .Ltail_test

    /* ---- store row result ---------------------------------------- */
.Lstore:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi                /* advance y cursor                 */
    subq    $1, %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
