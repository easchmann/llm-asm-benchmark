/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * 3-D explicit heat stencil (double precision, n x n x n, k fastest).
 * One time step = two sweeps:
 *
 *   B[i][j][k] = 0.25*A[i][j][k] + 0.125*(6-point neighbours of A)
 *   A[i][j][k] = 0.25*B[i][j][k] + 0.125*(6-point neighbours of B)
 *
 * which is exactly  B = A + 0.125*(D_i A + D_j A + D_k A)  and the same
 * from B back to A.  Only 1 <= i,j,k <= n-2 are written, boundaries stay
 * untouched and are only read.
 *
 * GNU as (AT&T), x86-64 System V.   AVX2 / AVX / SSE2 only.
 *
 * Register constants kept for the whole function:
 *      %r12 = n                %r13 = n*n
 *      %rbp = -n               %rdi = -n*n     (scaled-index constants)
 *      %rcx = (n-2)/4          %rsi = (n-2)&3  (vector chunks / tail)
 *      %r14 = A                %r15 = B
 *      %rbx = tsteps
 *      %ymm15 = 0.125          %ymm14 = 0.25
 *
 * The innermost loop vectorises over the contiguous k dimension
 * (4 doubles per iteration).  With %rax = p = &src[i][j][k]:
 *      -8(%rax)      = src[i][j][k-1 .. k+2]
 *       8(%rax)      = src[i][j][k+1 .. k+4]
 *       (%rax,%rbp,8) = p-8n   = src[i][j-1][..]
 *       (%rax,%r12,8) = p+8n   = src[i][j+1][..]
 *       (%rax,%rdi,8) = p-8n*n = src[i-1][j][..]
 *       (%rax,%r13,8) = p+8n*n = src[i+1][j][..]
 *       (%rax,%rdx,1) = p+doff = dst[i][j][..]
 * All loads are unaligned, so no alignment assumptions are made.
 */

        .text
        .p2align 5

/* ---------------------------------------------------------------------- */
/* SWEEP SRC,DST : one complete sweep  DST = 0.25*SRC + 0.125*neighbors    */
/* clobbers: %rax,%rdx,%r8,%r9,%r10,%r11,%ymm0..%ymm4,%xmm0,%xmm1         */
/* ---------------------------------------------------------------------- */
        .macro  SWEEP   SRC, DST

        movq    \DST, %rdx
        subq    \SRC, %rdx              /* doff = DST - SRC               */

        /* p = &SRC[1][1][1]  (first interior element of the first row)   */
        leaq    8(\SRC, %r13, 8), %rax  /* SRC + 8*n*n + 8                */
        leaq    (%rax, %r12, 8), %rax   /*     + 8*n                      */

        movq    %r12, %r8
        subq    $2, %r8                 /*  i counter = n-2               */

.Li\@:
        movq    %r12, %r9
        subq    $2, %r9                 /*  j counter = n-2               */

.Lj\@:
        movq    %rcx, %r10              /*  vector-chunk counter         */
        testq   %r10, %r10
        jz      .Lnovec\@

        .p2align 5
.Lvec\@:
        vmovupd  -8(%rax), %ymm0        /* src[i][j][k-1 .. k+2]          */
        vmovupd   8(%rax), %ymm1        /* src[i][j][k+1 .. k+4]          */
        vaddpd   %ymm1, %ymm0, %ymm2    /* k-neighbours                  */

        vmovupd  (%rax,%rbp,8), %ymm3   /* src[i][j-1][k .. k+3]          */
        vmovupd  (%rax,%r12,8), %ymm4   /* src[i][j+1][k .. k+3]          */
        vaddpd   %ymm4, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm2, %ymm2    /* + j-neighbours                */

        vmovupd  (%rax,%rdi,8), %ymm3   /* src[i-1][j][k .. k+3]          */
        vmovupd  (%rax,%r13,8), %ymm4   /* src[i+1][j][k .. k+3]          */
        vaddpd   %ymm4, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm2, %ymm2    /* + i-neighbours  => sum of 6   */

        vmovupd  (%rax), %ymm4          /* src[i][j][k .. k+3]  (center)  */
        vmulpd   %ymm14, %ymm4, %ymm4   /* 0.25 * center                 */
        vmulpd   %ymm15, %ymm2, %ymm2   /* 0.125 * neighbours            */
        vaddpd   %ymm2, %ymm4, %ymm2
        vmovupd  %ymm2, (%rax,%rdx,1)   /* dst[i][j][k .. k+3]           */

        addq    $32, %rax
        decq    %r10
        jnz     .Lvec\@

.Lnovec\@:
        movq    %rsi, %r11              /* tail count (0..3)             */
        testq   %r11, %r11
        jz      .Lnosc\@

        .p2align 4
.Lsc\@:
        vmovsd  -8(%rax), %xmm0
        vaddsd   8(%rax), %xmm0, %xmm0
        vmovsd  (%rax,%rbp,8), %xmm1
        vaddsd  (%rax,%r12,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax,%rdi,8), %xmm1
        vaddsd  (%rax,%r13,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1    /* 0.25 * center                 */
        vmulsd  %xmm15, %xmm0, %xmm0    /* 0.125 * neighbours            */
        vaddsd  %xmm0, %xmm1, %xmm0
        vmovsd  %xmm0, (%rax,%rdx,1)

        addq    $8, %rax
        decq    %r11
        jnz     .Lsc\@

.Lnosc\@:
        /* after the row p points at src[i][j][n-1];  +16 -> src[i][j+1][1] */
        addq    $16, %rax
        decq    %r9
        jnz     .Lj\@

        /* p is src[i][n-1][1];  +16n puts it at src[i+1][1][1]            */
        leaq    (%rax,%r12,8), %rax
        leaq    (%rax,%r12,8), %rax
        decq    %r8
        jnz     .Li\@
        .endm
/* ---------------------------------------------------------------------- */


        .globl  heat3d
        .type   heat3d, @function
        .p2align 5
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* tsteps                        */
        movq    %rsi, %r12              /* n                             */
        movq    %rdx, %r14              /* A                             */
        movq    %rcx, %r15              /* B                             */

        movq    %r12, %r13
        imulq   %r12, %r13              /* r13 = n*n                     */

        movq    %r12, %rbp
        negq    %rbp                    /* %rbp = -n                     */
        movq    %r13, %rdi
        negq    %rdi                    /* %rdi = -n*n                   */

        movq    %r12, %rcx
        subq    $2, %rcx                /* L = n-2                       */
        movq    %rcx, %rsi
        andq    $3, %rsi                /* tail count  = L & 3           */
        shrq    $2, %rcx                /* chunk count = L / 4           */

        vbroadcastsd .Lc0125(%rip), %ymm15
        vbroadcastsd .Lc02500(%rip), %ymm14

        testq   %rbx, %rbx
        jz      .Ldone

        .p2align 5
.Lstep:
        SWEEP   %r14, %r15              /* A -> B                        */
        SWEEP   %r15, %r14              /* B -> A                        */
        decq    %rbx
        jnz     .Lstep

.Ldone:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.Lc0125:
        .double 0.125
.Lc02500:
        .double 0.25
