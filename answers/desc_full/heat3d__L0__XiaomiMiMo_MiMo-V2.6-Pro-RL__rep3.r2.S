/* ==========================================================================
 *  heat3d.S    x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax
 *
 *      void heat3d(long tsteps, long n, double *A, double *B);
 *
 *      rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  Element (i,j,k) of an n x n x n array lives at the byte offset
 *      i*(8*n*n) + j*(8*n) + k*8          (k is the contiguous dimension),
 *  i.e. the linear index is ((i*n + j)*n + k).
 *
 *  Implementation notes
 *  --------------------
 *  * Only classic (non-VEX) SSE2 instructions are used, so the code runs on
 *    every x86-64 CPU; no function is called, everything is done inline.
 *  * The k dimension (the contiguous one) is processed with 2-wide SSE2
 *    vectors plus one scalar tail element when (n-2) is odd.  The arithmetic
 *    order is exactly the one of the C reference:
 *        c  = src(i,j,k)
 *        t1 = ((src(i+1,j,k) - 2.0*c) + src(i-1,j,k)) * 0.125
 *        t2 = ((src(i,j+1,k) - 2.0*c) + src(i,j-1,k)) * 0.125
 *        t3 = ((src(i,j,k+1) - 2.0*c) + src(i,j,k-1)) * 0.125
 *        dst(i,j,k) = ((t1 + t2) + t3) + c
 *  * Only interior points (1 <= i,j,k <= n-2) are written; the boundary rows
 *    and planes of both arrays are left untouched.
 *
 *  Register map (after the prologue)
 *      rdi  = tsteps counter
 *      rsi  = n
 *      rdx  = A            (kept unchanged)
 *      rcx  = B            (kept unchanged)
 *      r8   = 8*n          row stride
 *      r9   = 8*n*n        plane stride
 *      r10  = -plane stride
 *      r11  = -row stride
 *      xmm15 = (0.125, 0.125)
 *      xmm14 = (2.0, 2.0)
 *  Registers used inside the SWEEP macro
 *      r12, r13 = current source / destination plane base
 *      rax, rbx = current source / destination element pointer
 *      r14 = remaining planes (i), r15 = remaining rows (j),
 *      rbp = remaining k count in the current row
 * ========================================================================== */

/* -------------------------------------------------------------------------
 *  SWEEP sreg, dreg
 *
 *      compute dst(i,j,k) = stencil(src) for 1 <= i,j,k <= n-2
 *
 *  \sreg = source array base register, \dreg = destination array base
 *  register.  Uses rax, rbx, rbp, r12, r13, r14, r15 and xmm0..xmm10.
 *  Relies on rsi, r8, r9, r10, r11, xmm14, xmm15 as set up above.
 * ------------------------------------------------------------------------ */
        .macro  SWEEP sreg, dreg

        movq    \sreg, %r12              /* source array base               */
        movq    \dreg, %r13              /* destination array base          */
        addq    %r9, %r12                /* plane i = 1                     */
        addq    %r9, %r13
        movq    %rsi, %r14
        subq    $2, %r14                 /* i runs over n-2 planes          */

1:      leaq    8(%r12,%r8), %rax        /* rax = &src(i,1,1)               */
        leaq    8(%r13,%r8), %rbx        /* rbx = &dst(i,1,1)               */
        movq    %rsi, %r15
        subq    $2, %r15                 /* j runs over n-2 rows            */

2:      movq    %rsi, %rbp
        subq    $2, %rbp                 /* rbp = n-2 = # of k values       */
        cmpq    $2, %rbp
        jb      6f                       /* 0 or 1 k left -> scalar tail    */

        /* ---------------- two k values at a time (SSE2) ---------------- */
3:      movupd  (%rax),         %xmm0    /* c   = src(i,j,k..k+1)           */
        movupd  8(%rax),        %xmm1    /*     = src(i,j,k+1..k+2)         */
        movupd  -8(%rax),       %xmm2    /*     = src(i,j,k-1..k)           */
        movupd  (%rax,%r9),     %xmm3    /*     = src(i+1,j,k..k+1)         */
        movupd  (%rax,%r10),    %xmm4    /*     = src(i-1,j,k..k+1)         */
        movupd  (%rax,%r8),     %xmm5    /*     = src(i,j+1,k..k+1)         */
        movupd  (%rax,%r11),    %xmm6    /*     = src(i,j-1,k..k+1)         */

        movapd  %xmm0, %xmm7
        mulpd   %xmm14, %xmm7            /* 2.0 * c                         */

        movapd  %xmm3, %xmm8
        subpd   %xmm7, %xmm8             /* src(i+1) - 2c                   */
        addpd   %xmm4, %xmm8             /*            + src(i-1)           */
        mulpd   %xmm15, %xmm8            /* t1                              */

        movapd  %xmm5, %xmm9
        subpd   %xmm7, %xmm9
        addpd   %xmm6, %xmm9
        mulpd   %xmm15, %xmm9            /* t2                              */

        movapd  %xmm1, %xmm10
        subpd   %xmm7, %xmm10
        addpd   %xmm2, %xmm10
        mulpd   %xmm15, %xmm10           /* t3                              */

        addpd   %xmm9,  %xmm8            /* t1 + t2                         */
        addpd   %xmm10, %xmm8            /*        + t3                     */
        addpd   %xmm0,  %xmm8            /*        + c                      */
        movupd  %xmm8, (%rbx)            /* dst(i,j,k..k+1)                 */

        addq    $16, %rax
        addq    $16, %rbx
        subq    $2, %rbp
        cmpq    $2, %rbp
        jae     3b

        /* ---------------- scalar tail (0 or 1 k) ----------------------- */
6:      testq   %rbp, %rbp
        jz      5f

4:      movsd   (%rax),         %xmm0    /* c                               */
        movsd   8(%rax),        %xmm1    /* k+1                             */
        movsd   -8(%rax),       %xmm2    /* k-1                             */
        movsd   (%rax,%r9),     %xmm3    /* i+1                             */
        movsd   (%rax,%r10),    %xmm4    /* i-1                             */
        movsd   (%rax,%r8),     %xmm5    /* j+1                             */
        movsd   (%rax,%r11),    %xmm6    /* j-1                             */

        movsd   %xmm0, %xmm7
        mulsd   %xmm14, %xmm7            /* 2.0 * c                         */

        movsd   %xmm3, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm15, %xmm8            /* t1                              */

        movsd   %xmm5, %xmm9
        subsd   %xmm7, %xmm9
        addsd   %xmm6, %xmm9
        mulsd   %xmm15, %xmm9            /* t2                              */

        movsd   %xmm1, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm2, %xmm10
        mulsd   %xmm15, %xmm10           /* t3                              */

        addsd   %xmm9,  %xmm8
        addsd   %xmm10, %xmm8
        addsd   %xmm0,  %xmm8
        movsd   %xmm8, (%rbx)

        addq    $8, %rax
        addq    $8, %rbx

        /* ---------------- next row: j = j+1, k = 1 --------------------- */
5:      addq    $16, %rax                /* (i,j,n-1) -> (i,j+1,1)          */
        addq    $16, %rbx
        decq    %r15
        jnz     2b

        /* ---------------- next plane: i = i+1 -------------------------- */
        addq    %r9, %r12
        addq    %r9, %r13
        decq    %r14
        jnz     1b
        .endm


        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d,@function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (,%rsi,8), %r8           /* r8 = 8*n       row   stride     */
        movq    %r8, %r9
        imulq   %rsi, %r9                /* r9 = 8*n*n     plane stride     */
        movq    %r9, %r10
        negq    %r10                     /* r10 = -plane stride             */
        movq    %r8, %r11
        negq    %r11                     /* r11 = -row   stride             */

        movupd  .LC0(%rip), %xmm15       /* 0.125, 0.125                    */
        movupd  .LC1(%rip), %xmm14       /* 2.0,   2.0                      */

        .p2align 4
.Ltloop:
        SWEEP   %rdx, %rcx               /* A -> B                          */
        SWEEP   %rcx, %rdx               /* B -> A                          */
        decq    %rdi                     /* tsteps                          */
        jnz     .Ltloop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  16
.LC0:
        .double 0.125, 0.125
        .align  16
.LC1:
        .double 2.0, 2.0
