/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Computes y = L*x for an n x n lower triangular matrix L stored
 * row-major (element (i,j) at L[i*n+j], only j <= i is meaningful).
 * x, y have n elements; the arrays are guaranteed not to overlap and
 * n >= 1.
 *
 * Implementation: one outer loop over the rows i = 0 .. n-1; row i is
 * contiguous in memory and its dot product with x[0..i] is computed
 * with AVX 4-lane (256-bit) accumulators, followed by an optional
 * 4-wide step and a 0..3 element scalar tail.  All vector loads are
 * unaligned (no alignment can be assumed) and every vector load is
 * guarded by the element counter, so nothing outside the lower
 * triangle (or outside the arrays) is ever read.
 *
 * Registers:
 *   rdi = n (unchanged)          rsi = L row base (advances)
 *   rdx = x base (unchanged)     rcx = &y[i] (advances)
 *   r10 = 8*n (row stride)       r11 = i
 *   r8  = elements left in row   rax = pL   r9 = pX
 *   ymm0/ymm1 = vector sums      xmm6 = scalar tail sum
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        leaq    0(,%rdi,8), %r10        /* r10 = 8*n = byte stride of a row of L */
        xorl    %r11d, %r11d            /* i = 0 */

.Lrows:
        movq    %r11, %r8
        incq    %r8                     /* m = i+1 elements: j = 0 .. i       */
        movq    %rsi, %rax              /* pL = base of row i                 */
        movq    %rdx, %r9               /* pX = x                             */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator A (4 lanes)            */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator B (4 lanes)            */
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar tail accumulator            */

        /* ---- phase 1: 8 doubles per iteration (2 ymm per array) ---- */
        cmpq    $8, %r8
        jb      .Lphase2
.Lv8:
        vmovupd (%rax), %ymm2
        vmovupd (%r9), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm2
        vmovupd 32(%r9), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %r9
        subq    $8, %r8
        cmpq    $8, %r8
        jae     .Lv8

        /* ---- phase 2: one 4-double (256-bit) step ----------------- */
.Lphase2:
        cmpq    $4, %r8
        jb      .Ltail
        vmovupd (%rax), %ymm2
        vmovupd (%r9), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %r9
        subq    $4, %r8

        /* ---- phase 3: scalar tail, 0 .. 3 elements --------------- */
.Ltail:
        testq   %r8, %r8
        jz      .Lreduce
.Ltloop:
        vmovsd  (%rax), %xmm2
        vmovsd  (%r9), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %rax
        addq    $8, %r9
        decq    %r8
        jnz     .Ltloop

        /* ---- horizontal reduction and store of y[i] ------------- */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm2   /* high half of A           */
        vaddpd  %xmm2, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm2   /* high half of B           */
        vaddpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 lanes in xmm0          */
        vpermilpd $1, %xmm0, %xmm2      /* swap the two lanes       */
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0     /* add the scalar tail      */
        vmovsd  %xmm0, (%rcx)           /* y[i] = dot               */

        /* ---- next row ------------------------------------------- */
        incq    %r11
        addq    %r10, %rsi              /* next row of L            */
        addq    $8, %rcx                /* next element of y        */
        cmpq    %rdi, %r11
        jb      .Lrows

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
