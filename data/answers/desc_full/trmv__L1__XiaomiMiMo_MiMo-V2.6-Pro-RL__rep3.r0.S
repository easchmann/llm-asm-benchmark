/*
 *  void trmv(long n, const double *L, const double *x, double *y)
 *
 *  Lower triangular matrix-vector product.  L is stored row-major as an
 *  n x n matrix (element (i,j) at L[i*n + j]); only the entries with j <= i
 *  take part in the computation, the rest of L is ignored:
 *
 *      y[i] = sum_{j = 0}^{i} L[i*n + j] * x[j],   i = 0 .. n-1
 *
 *  L and x are read-only, y is write-only, the three arrays never overlap,
 *  and n >= 1.
 *
 *  System V AMD64 ABI (Linux), AT&T syntax.
 *
 *      rdi = n,  rsi = L,  rdx = x,  rcx = y
 *
 *  Internal register usage (every register used is caller-saved):
 *
 *      r10 = 8*n      byte distance between two consecutive rows of L
 *      r11 = i+1      number of products that belong to the current row
 *      r8  = loop / leftover counter
 *      rax = cursor into the current row of L
 *      r9  = cursor into x
 *      ymm0..ymm3 = vector accumulators, 16 doubles per inner step
 *      xmm6       = accumulator for the 0..3 trailing scalar products
 *
 *  All loads are unaligned (vmovupd / vmovsd) and every load stays inside
 *  the bounds of the row of L and of x, so no over-fetching happens.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .align  16
trmv:
        leaq    (,%rdi,8), %r10     /* r10 = n*8 : L row stride            */
        movl    $1, %r11d           /* r11 = i+1 : terms in row i = 0      */

        .align  16
.Lrow:
        movq    %rsi, %rax          /* rax = &L[i][0]                      */
        movq    %rdx, %r9           /* r9  = &x[0]                         */

        vxorpd  %ymm0, %ymm0, %ymm0 /* clear the four vector accumulators  */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6 /* clear the scalar tail accumulator   */

        /* ---- 16 products per iteration: 4 x 256 bit ----------------- */
        movq    %r11, %r8
        shrq    $4, %r8             /* r8 = (i+1) / 16                     */
        jz      .Lrem8

        .align  16
.Lloop16:
        vmovupd (%rax), %ymm4
        vmovupd (%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rax), %ymm4
        vmovupd 32(%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rax), %ymm4
        vmovupd 64(%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rax), %ymm4
        vmovupd 96(%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rax
        addq    $128, %r9
        decq    %r8
        jnz     .Lloop16

        /* ---- 8 leftover products? ---------------------------------- */
.Lrem8:
        testb   $8, %r11b
        jz      .Lrem4
        vmovupd (%rax), %ymm4
        vmovupd (%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rax), %ymm4
        vmovupd 32(%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        addq    $64, %rax
        addq    $64, %r9

        /* ---- 4 leftover products? ---------------------------------- */
.Lrem4:
        testb   $4, %r11b
        jz      .Lrem1
        vmovupd (%rax), %ymm4
        vmovupd (%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rax
        addq    $32, %r9

        /* ---- 0..3 scalar leftover products ------------------------- */
.Lrem1:
        movl    %r11d, %r8d
        andl    $3, %r8d
        jz      .Lfinish
.Lloop1:
        vmovsd  (%rax), %xmm4
        vmovsd  (%r9), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %rax
        addq    $8, %r9
        decq    %r8
        jnz     .Lloop1

        /* ---- horizontal reduction and store of y[i] ---------------- */
.Lfinish:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0      /* ymm0 = 16 partial sums       */

        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0       /* xmm0 = [a0+a2, a1+a3]        */
        vunpckhpd %xmm0, %xmm0, %xmm4     /* xmm4[0] = a1+a3              */
        vaddsd  %xmm4, %xmm0, %xmm0       /* xmm0[0] = sum of 16 terms    */
        vaddsd  %xmm6, %xmm0, %xmm0       /* plus the scalar leftovers    */
        vmovsd  %xmm0, (%rcx)             /* y[i] = result                */

        /* ---- next row ---------------------------------------------- */
        addq    %r10, %rsi                /* L  += n                     */
        addq    $8, %rcx                  /* y  += 1                     */
        incq    %r11                      /* i+1 -> i+2                  */
        cmpq    %rdi, %r11
        jbe     .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
