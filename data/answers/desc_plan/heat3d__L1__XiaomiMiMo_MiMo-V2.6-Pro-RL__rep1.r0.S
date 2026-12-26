/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 * SSE2 only (2 doubles per vector), leaf function, no calls.
 *
 * Layout: element (i,j,k) is at base + i*(8*n*n) + j*(8*n) + k*8.
 * Each timestep = two sweeps (A->B, then B->A), so we run one sweep
 * body 2*tsteps times, exchanging src/dst after every sweep.
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        cmpq    $1, %rdi
        jl      .Lret                   /* tsteps < 1 : nothing to do   */
        cmpq    $3, %rsi
        jl      .Lret                   /* n < 3 : no interior points   */

        leaq    (,%rsi,8), %r14         /* r14 = 8*n    = j-stride      */
        movq    %rsi, %rax
        imulq   %rsi, %rax              /* n*n */
        leaq    (,%rax,8), %r15         /* r15 = 8*n*n  = i-stride      */

        movq    %rsi, %rbx              /* rbx = n                      */
        movq    %rdx, %r12              /* r12 = src (A)                */
        movq    %rcx, %r13              /* r13 = dst (B)                */
        movq    %rcx, %rbp
        subq    %rdx, %rbp              /* rbp = dst - src (delta)      */

        leaq    (%rdi,%rdi), %rdi       /* 2*tsteps sweeps              */

        movapd  .Lc125(%rip), %xmm11    /* (0.125, 0.125)               */

        /**** sweep loop ************************************************/
.Lsweep:
        /* R0 = &src[1][1][1] = src + istride + jstride + 8            */
        movq    %r12, %rax
        addq    %r15, %rax
        addq    %r14, %rax
        leaq    8(%rax), %rax
        movq    %rax, 8(%rsp)           /* R: &src[i][j][1]             */
        leaq    -2(%rbx), %rax          /* m = n-2                      */
        movq    %rax, (%rsp)            /* i counter                    */

        /**** i loop (planes) ******************************************/
.Li:
        leaq    -2(%rbx), %r11          /* j counter = n-2              */

        /**** j loop (rows) ********************************************/
.Lj:
        movq    8(%rsp), %rax           /* &src[i][j][1]                */
        movq    %rax, %rsi
        subq    %r15, %rsi              /* &src[i-1][j][1]              */
        leaq    (%rax,%r15), %r8        /* &src[i+1][j][1]              */
        movq    %rax, %rcx
        subq    %r14, %rcx              /* &src[i][j-1][1]              */
        leaq    (%rax,%r14), %rdx       /* &src[i][j+1][1]              */
        movq    %rax, %r9
        addq    %rbp, %r9               /* &dst[i][j][1]                */
        leaq    -2(%rbx), %r10
        shrq    $1, %r10                /* full 2-wide chunk count      */

        testq   %r10, %r10
        jz      .Ltail

        .p2align 4
        /**** k loop: 2 doubles per iteration, k = 1 .. n-2 ************/
.Lkvec:
        /* xmm0 = src[i][j][k], src[i][j][k+1]                         */
        movupd  (%rax),   %xmm0
        /* xmm1 = src[i][j][k-1], src[i][j][k]                         */
        movupd  -8(%rax), %xmm1
        /* xmm2 = src[i][j][k+1], src[i][j][k+2]   (loads end at n-1)  */
        movupd  8(%rax),  %xmm2
        movupd  (%rcx),   %xmm3         /* i,j-1 row                   */
        movupd  (%rdx),   %xmm4         /* i,j+1 row                   */
        movupd  (%rsi),   %xmm5         /* i-1,j row                   */
        movupd  (%r8),    %xmm6         /* i+1,j row                   */

        movapd  %xmm0, %xmm7
        addpd   %xmm0, %xmm7            /* 2*src[k]                    */

        movapd  %xmm6, %xmm8
        subpd   %xmm7, %xmm8
        addpd   %xmm5, %xmm8            /* t_i                         */
        movapd  %xmm4, %xmm9
        subpd   %xmm7, %xmm9
        addpd   %xmm3, %xmm9            /* t_j                         */
        movapd  %xmm2, %xmm10
        subpd   %xmm7, %xmm10
        addpd   %xmm1, %xmm10           /* t_k                         */

        /* res = ((c + .125*t_i) + .125*t_j) + .125*t_k                */
        mulpd   %xmm11, %xmm8
        movapd  %xmm0, %xmm12
        addpd   %xmm8, %xmm12
        mulpd   %xmm11, %xmm9
        addpd   %xmm9, %xmm12
        mulpd   %xmm11, %xmm10
        addpd   %xmm10, %xmm12

        movupd  %xmm12, (%r9)

        addq    $16, %rax
        addq    $16, %rcx
        addq    $16, %rdx
        addq    $16, %rsi
        addq    $16, %r8
        addq    $16, %r9
        decq    %r10
        jnz     .Lkvec

.Ltail:
        /* (n-2) odd  <=>  n odd: one leftover k = n-2 per row.
           All pointers already sit at that k.  Scalar computation
           using only k-1, k, k+1 is used, and only the interior
           element k = n-2 is stored.                                  */
        testb   $1, %bl
        jz      .Lrow
        movsd   (%rax),   %xmm0         /* src[i][j][n-2]               */
        movsd   -8(%rax), %xmm1         /* src[i][j][n-3]               */
        movsd   8(%rax),  %xmm2         /* src[i][j][n-1] (boundary)    */
        movsd   (%rcx),   %xmm3         /* src[i][j-1][n-2]             */
        movsd   (%rdx),   %xmm4         /* src[i][j+1][n-2]             */
        movsd   (%rsi),   %xmm5         /* src[i-1][j][n-2]             */
        movsd   (%r8),    %xmm6         /* src[i+1][j][n-2]             */

        movsd   %xmm0, %xmm7
        addsd   %xmm0, %xmm7            /* 2*c                          */
        movsd   %xmm6, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm5, %xmm8            /* t_i                          */
        movsd   %xmm4, %xmm9
        subsd   %xmm7, %xmm9
        addsd   %xmm3, %xmm9            /* t_j                          */
        movsd   %xmm2, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm1, %xmm10           /* t_k                          */

        mulsd   %xmm11, %xmm8
        movsd   %xmm0, %xmm12
        addsd   %xmm8, %xmm12
        mulsd   %xmm11, %xmm9
        addsd   %xmm9, %xmm12
        mulsd   %xmm11, %xmm10
        addsd   %xmm10, %xmm12

        movsd   %xmm12, (%r9)

.Lrow:
        addq    %r14, 8(%rsp)           /* next j row                   */
        decq    %r11
        jnz     .Lj

        /* after the j loop R = &src[i][n-1][1]; +2*jstride = &src[i+1][1][1] */
        addq    %r14, 8(%rsp)
        addq    %r14, 8(%rsp)
        decq    (%rsp)
        jnz     .Li

        /* swap src/dst roles for the next sweep                       */
        xchg    %r12, %r13
        negq    %rbp
        decq    %rdi
        jnz     .Lsweep

.Lret:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata, "a", @progbits
        .align 16
.Lc125:
        .double 0.125
        .double 0.125

        .section .note.GNU-stack, "", @progbits
