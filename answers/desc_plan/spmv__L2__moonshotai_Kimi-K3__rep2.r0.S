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
 * Requires AVX2 (vgatherdpd). No AVX-512, no FMA.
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

    leaq    -32(%r10), %r11         /* last legal 32-byte vector start  */

    /* ---- vector inner loop: 4 nonzeros per iteration ------------- */
.Lvec_test:
    cmpq    %r11, %rax              /* while at least 32 bytes remain   */
    ja      .Lreduce

    vmovdqu (%rax), %ymm2           /* four 64-bit column indices       */
    vpcmpeqd %ymm3, %ymm3, %ymm3    /* all-ones mask (gather zeroes it) */
    vgatherdpd %ymm3, (%r9,%ymm2,8), %ymm1   /* x[col[k..k+3]]          */
    vmovupd (%rax,%r8), %ymm4       /* val[k..k+3] via col+delta        */
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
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
