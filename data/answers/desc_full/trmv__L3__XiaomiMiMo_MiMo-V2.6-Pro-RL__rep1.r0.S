/*
 * trmv -- y = L * x  for a lower triangular n x n matrix L (row-major).
 *
 *     void trmv(long n, const double *L, const double *x, double *y);
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * System V AMD64 ABI:  rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Implementation: for every row of L a vectorised dot product is formed.
 * The inner loop processes 16 doubles per iteration using four independent
 * accumulators (8 independent 32-byte loads), followed by a partial loop of
 * 8, a partial loop of 4 and a scalar tail of at most 3 elements.
 *
 * Partial vector loads are only performed when at least 8/4 elements of the
 * current row remain, so only elements with column index j <= i are ever
 * touched (the garbage above the diagonal is never read).
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4

trmv:
        movq    %rcx, %r11              /* yp = &y[0]                            */
        movq    $1, %r9                 /* count = i + 1  (i = 0 on entry)       */

/* ---- row loop: rsi = &L[i][0], r9 = i + 1 ------------------------------- */
.Lrow:
        movq    %r9, %r8                /* remaining = number of terms in row i  */
        movq    %rsi, %r10              /* pL = &L[i][0]                         */
        movq    %rdx, %rax              /* px = &x[0]                            */

        vpxor   %ymm0, %ymm0, %ymm0     /* 4 accumulators                        */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3

        cmpq    $16, %r8
        jb      .Llt16

        .p2align 4
.Lloop16:
        vmovupd (%r10), %ymm4
        vmovupd 32(%r10), %ymm5
        vmovupd 64(%r10), %ymm6
        vmovupd 96(%r10), %ymm7
        vmulpd  (%rax), %ymm4, %ymm4
        vmulpd  32(%rax), %ymm5, %ymm5
        vmulpd  64(%rax), %ymm6, %ymm6
        vmulpd  96(%rax), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %rax
        subq    $16, %r8
        cmpq    $16, %r8
        jae     .Lloop16

/* ---- partial blocks of 8 and 4 ----------------------------------------- */
.Llt16:
        cmpq    $8, %r8
        jb      .Llt8
        vmovupd (%r10), %ymm4
        vmovupd 32(%r10), %ymm5
        vmulpd  (%rax), %ymm4, %ymm4
        vmulpd  32(%rax), %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %rax
        subq    $8, %r8

.Llt8:
        cmpq    $4, %r8
        jb      .Lreduce
        vmovupd (%r10), %ymm4
        vmulpd  (%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %rax
        subq    $4, %r8

/* ---- horizontal reduction of the four accumulators --------------------- */
.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vhaddpd         %xmm0, %xmm0, %xmm0    /* scalar sum in the low lane */

/* ---- scalar tail: 0..3 remaining elements ------------------------------ */
        testq   %r8, %r8
        jz      .Lrowdone
.Lloop1:
        vmovsd  (%r10), %xmm1
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r10
        addq    $8, %rax
        decq    %r8
        jnz     .Lloop1

/* ---- store y[i] and advance to the next row ---------------------------- */
.Lrowdone:
        vmovsd  %xmm0, (%r11)                  /* y[i] = result               */
        addq    $8, %r11
        leaq    (%rsi,%rdi,8), %rsi            /* L += n  (next row)          */
        incq    %r9                            /* count++  (i+1)              */
        cmpq    %rdi, %r9                      /* unsigned: count <= n ?      */
        jbe     .Lrow

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
