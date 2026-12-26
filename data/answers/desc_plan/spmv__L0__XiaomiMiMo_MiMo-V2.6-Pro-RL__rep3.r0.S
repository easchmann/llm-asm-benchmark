/* ===========================================================================
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * CSR:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * System V AMD64:  rdi=nrows  rsi=ncols  rdx=rowptr  rcx=col
 *                  r8=val   r9=x   [rsp+8]=y
 *
 * Only caller-saved registers are used (no rbx/rbp/r12-r15), so nothing is
 * pushed and rsp stays fixed; [rsp+8] is read once at entry.
 *
 * Notes on the implementation:
 *  - SSE2 / AVX / AVX2 only (no AVX-512, no FMA, no SSE3, no function calls).
 *  - Vector work: 32-byte unaligned loads of val[] and col[], AVX2 gather of
 *    4 doubles from x, AVX multiply.  Mask register must be re-created before
 *    every gather (vgather* clears the mask elements it consumes).
 *  - Summation order is *exactly* the order of the C loop: for each nonzero,
 *    one rounding multiply and one rounding add, added to the running sum in
 *    program order.  Hence the result is bit-for-bit identical to the C code
 *    (incl. empty rows -> +0.0, NaNs, signed zeros).  The lanes of the vector
 *    products are therefore extracted and added one by one, instead of being
 *    reduced pairwise at the end of the row (that would change the result by
 *    a few ulp).
 * ===========================================================================*/

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %rsi           /* cursor over y[]             */
        movq    %rcx, %r11              /* cursor over col[]           */
        /* r8 = cursor over val[], rdx = cursor over rowptr[]           */
        testq   %rdi, %rdi
        jz      .Lret

        .p2align 4
.Lrow:
        /* --- per-row setup ------------------------------------------ */
        movq    (%rdx), %rax            /* kstart = rowptr[i]          */
        movq    8(%rdx), %rcx           /* kend   = rowptr[i+1]        */
        addq    $8, %rdx                /* rowptr cursor for next row  */
        subq    %rax, %rcx              /* n  = kend - kstart          */
        leaq    (%r8,%rcx,8), %r10      /* end    = free end of the row*/
        andq    $-4, %rcx               /* n4 = n & ~3                 */
        leaq    (%r8,%rcx,8), %rax      /* vecEnd = end of 4-wide work */
        andq    $-8, %rcx               /* n8 = n & ~7                 */
        leaq    (%r8,%rcx,8), %rcx      /* end8   = end of 8-wide work */

        vxorpd  %xmm0, %xmm0, %xmm0     /* s = 0.0 (as in the C code)  */

        /* --- vector loop, 8 nonzeros per iteration ------------------- */
        cmpq    %rcx, %r8
        jae     .Lvec
        .p2align 4
.Lfull:
        /* group A: 4 nonzeros -> 4 products in ymm2                    */
        vpcmpeqd %ymm4, %ymm4, %ymm4            /* mask = all ones      */
        vmovupd   0(%r8),  %ymm3                /* val[k..k+3]          */
        vmovdqu   0(%r11), %ymm1                /* col[k..k+3]          */
        vgatherqpd %ymm4, (%r9,%ymm1,8), %ymm2  /* x[col[]]  (mask die) */
        vmulpd    %ymm3, %ymm2, %ymm2           /* 4 products           */

        /* group B started while the adds of group A will be executed   */
        vpcmpeqd %ymm9, %ymm9, %ymm9
        vmovupd  32(%r8),  %ymm7
        vmovdqu  32(%r11), %ymm8
        vgatherqpd %ymm9, (%r9,%ymm8,8), %ymm10
        vmulpd   %ymm7, %ymm10, %ymm10

        /* accumulate group A in program order (bit-identical to C)     */
        vaddsd     %xmm2, %xmm0, %xmm0          /* s += p0              */
        vpermilpd  $1, %xmm2, %xmm11            /* pick p1              */
        vaddsd     %xmm11, %xmm0, %xmm0         /* s += p1              */
        vextractf128 $1, %ymm2, %xmm12          /* [p2,p3]              */
        vaddsd     %xmm12, %xmm0, %xmm0         /* s += p2              */
        vpermilpd  $1, %xmm12, %xmm13           /* pick p3              */
        vaddsd     %xmm13, %xmm0, %xmm0         /* s += p3              */

        /* accumulate group B in program order                          */
        vaddsd     %xmm10, %xmm0, %xmm0
        vpermilpd  $1, %xmm10, %xmm14
        vaddsd     %xmm14, %xmm0, %xmm0
        vextractf128 $1, %ymm10, %xmm15
        vaddsd     %xmm15, %xmm0, %xmm0
        vpermilpd  $1, %xmm15, %xmm14
        vaddsd     %xmm14, %xmm0, %xmm0

        addq     $64, %r8
        addq     $64, %r11
        cmpq     %rcx, %r8
        jb       .Lfull

        /* --- vector remainder: one group of 4 ------------------------- */
        .p2align 4
.Lvec:
        cmpq    %rax, %r8
        jae     .Ltail
.Lvec1:
        vpcmpeqd  %ymm4, %ymm4, %ymm4
        vmovupd   (%r8),  %ymm3
        vmovdqu   (%r11), %ymm1
        vgatherqpd %ymm4, (%r9,%ymm1,8), %ymm2
        vmulpd    %ymm3, %ymm2, %ymm2
        vaddsd     %xmm2, %xmm0, %xmm0
        vpermilpd  $1, %xmm2, %xmm5
        vaddsd     %xmm5, %xmm0, %xmm0
        vextractf128 $1, %ymm2, %xmm5
        vaddsd     %xmm5, %xmm0, %xmm0
        vpermilpd  $1, %xmm5, %xmm6
        vaddsd     %xmm6, %xmm0, %xmm0

        addq    $32, %r8
        addq    $32, %r11
        cmpq    %rax, %r8
        jb      .Lvec1

        /* --- scalar tail: 0..3 nonzeros ------------------------------- */
.Ltail:
        cmpq    %r10, %r8
        jae     .Lstore
.Ltail1:
        movq    (%r11), %rcx                    /* col[k]              */
        vmovsd  (%r8), %xmm2                    /* val[k]              */
        vmulsd  (%r9,%rcx,8), %xmm2, %xmm2       /* * x[col[k]]         */
        vaddsd  %xmm2, %xmm0, %xmm0              /* s += ...            */
        addq    $8, %r8
        addq    $8, %r11
        cmpq    %r10, %r8
        jb      .Ltail1

        /* --- store y[i] and advance ----------------------------------- */
.Lstore:
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lrow

.Lret:
        vzeroupper
        ret

        .size   spmv, .-spmv
