/*
 *  void trmv(long n, const double *L, const double *x, double *y);
 *
 *      y[i] = sum_{j=0..i} L[i*n + j] * x[j]        for i = 0 .. n-1
 *
 *  System V AMD64 ABI:  rdi = n,  rsi = L,  rdx = x,  rcx = y
 *
 *  L is stored row-major, so one row of L is contiguous in memory and the
 *  inner product of a row with x can be vectorised over the row.  For row i
 *  exactly the i+1 elements L[i*n + 0 .. i] are read (never anything above
 *  the diagonal), and no element outside the three arrays is ever accessed.
 *
 *  Uses AVX (double precision, 4 lanes) plus scalar/SSE parts for the
 *  non-multiple-of-4 remainders; no AVX-512, no calls.
 *
 *  Registers:
 *      rdi  = rows still to do
 *      r9   = 8*n          row stride in bytes
 *      r8   = i+1          length of the current row
 *      rsi  = L + i*n      start of the current row
 *      rdx  = x            (constant)
 *      rcx  = y + i        (output pointer)
 *      rax  = running cursor through the current row of L
 *      r11  = running cursor through x
 *      r10  = loop/carrier counts
 *      ymm4,ymm5 = 8-element main accumulators
 *      ymm6      = 4-element tail accumulator
 *      xmm3      = 2-element tail accumulator
 *      xmm2      = 1-element tail accumulator
 */

        .text
        .align  16
        .globl  trmv
        .type   trmv, @function
trmv:
        movq    %rdi, %r9
        salq    $3, %r9              /* r9 = 8*n : row stride in bytes   */
        movq    $1, %r8              /* r8 = i+1 : length of current row */

        .align  16
.Lrow:
        movq    %rsi, %rax           /* scan cursor over the L row       */
        movq    %rdx, %r11           /* scan cursor over x               */
        movq    %r8, %r10
        shrq    $3, %r10             /* r10 = (i+1)/8 full vectors       */

        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vpxor   %xmm3, %xmm3, %xmm3
        vpxor   %xmm2, %xmm2, %xmm2

        testq   %r10, %r10
        jz      .Ltail

        .align  16
.Lvec8:                                 /* 8 doubles per iteration        */
        vmovupd (%rax), %ymm0
        vmovupd 32(%rax), %ymm1
        vmulpd  (%r11), %ymm0, %ymm0
        vmulpd  32(%r11), %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        addq    $64, %rax
        addq    $64, %r11
        decq    %r10
        jnz     .Lvec8

.Ltail:                                 /* remainder: 0..7 elements       */
        movq    %r8, %r10
        andq    $7, %r10
        cmpq    $4, %r10
        jb      .Ltail2
        vmovupd (%rax), %ymm0           /* up to 4 elements               */
        vmulpd  (%r11), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %r10
.Ltail2:
        cmpq    $2, %r10
        jb      .Ltail1
        vmovupd (%rax), %xmm0           /* up to 2 elements               */
        vmulpd  (%r11), %xmm0, %xmm0
        vaddpd  %xmm0, %xmm3, %xmm3
        addq    $16, %rax
        addq    $16, %r11
        subq    $2, %r10
.Ltail1:
        testq   %r10, %r10
        jz      .Lsum
        vmovsd  (%rax), %xmm0           /* last element (if any)          */
        vmulsd  (%r11), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2

.Lsum:                                  /* horizontal reduction           */
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx)           /* y[i] = <row i, x>              */

        addq    $8, %rcx                /* y++                            */
        addq    %r9, %rsi               /* L += n : next row              */
        incq    %r8                     /* row is one element longer      */
        decq    %rdi                    /* rows left                      */
        jnz     .Lrow

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
