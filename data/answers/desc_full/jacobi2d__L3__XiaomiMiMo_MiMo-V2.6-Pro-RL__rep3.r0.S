/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   Row-major n x n matrices, element (i,j) at index i*n + j.
 *   Per timestep (done 2*tsteps times, alternating A->B and B->A):
 *       Dst[i][j] = 0.2*(Src[i][j] + Src[i][j-1] + Src[i][j+1]
 *                        + Src[i-1][j] + Src[i+1][j])
 *   for 1 <= i,j <= n-2; borders are never touched.
 *
 *   Vectorised with AVX (4 doubles / iteration) + scalar tail.
 *   Load sharing: the "center" vector of chunk k is the "left" vector of
 *   chunk k+1 and the "right" vector of chunk k is the "center" of k+1,
 *   so only 1 new row-i vector per 4 results is fetched (plus up/down).
 *   All accesses stay inside row i (cols 0 .. n-1) since a full chunk is
 *   only executed when 4k+5 <= n-1, so no out-of-bounds / page-crossing
 *   read can happen.
 */

        .file   "jacobi2d.S"

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                       */
        movq    %rsi, %r13              /* n                            */
        movq    %rdx, %r14              /* src pointer (initially A)    */
        movq    %rcx, %r15              /* dst pointer (initially B)    */

        testq   %r12, %r12
        jle     .Ldone
        cmpq    $3, %r13
        jl      .Ldone

        vbroadcastsd .LC0(%rip), %ymm6  /* 0.2 x 4                      */
        movsd   .LC0(%rip), %xmm7       /* 0.2                          */

        .p2align 4
.Ltsteps:
        movl    $2, %ebp                /* two sweeps per timestep      */

        .p2align 4
.Lsweep:
        leaq    (,%r13,8), %r11         /* row stride in bytes = 8*n    */
        movq    %r14, %r9               /* src row i-1 (up)             */
        leaq    (%r14,%r11), %r8        /* src row i   (center)         */
        leaq    (%r14,%r11,2), %r10     /* src row i+1 (down)           */
        leaq    (%r15,%r11), %rdi       /* dst row i                    */
        leaq    -2(%r13), %rsi          /* number of interior rows      */

        .p2align 4
.Lrow:
        leaq    -2(%r13), %rcx          /* interior columns             */
        movq    %rcx, %rax
        shrq    $2, %rcx                /* full vector chunks (4 cols)  */
        andl    $3, %eax                /* leftover scalar columns      */
        xorl    %edx, %edx              /* byte offset inside the row   */

        testq   %rcx, %rcx
        jz      .Lscalar

        vmovupd (%r8,%rdx), %ymm1       /* cols 4k+0 .. 4k+3 : left     */
        vmovupd 8(%r8,%rdx), %ymm0      /* cols 4k+1 .. 4k+4 : center   */

        .p2align 4
.Lvec:
        vmovupd 16(%r8,%rdx), %ymm2     /* cols 4k+2 .. 4k+5 : right    */
        vmovupd 8(%r9,%rdx),  %ymm3     /* up                           */
        vmovupd 8(%r10,%rdx), %ymm4     /* down                         */
        vaddpd  %ymm1, %ymm0, %ymm5     /* center + left                */
        vaddpd  %ymm2, %ymm5, %ymm5     /* + right                      */
        vaddpd  %ymm3, %ymm5, %ymm5     /* + up                         */
        vaddpd  %ymm4, %ymm5, %ymm5     /* + down                       */
        vmulpd  %ymm6, %ymm5, %ymm5     /* * 0.2                        */
        vmovupd %ymm5, 8(%rdi,%rdx)     /* dst[i][j .. j+3]             */
        vmovapd %ymm0, %ymm1            /* slide window                 */
        vmovapd %ymm2, %ymm0
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec

.Lscalar:
        testl   %eax, %eax
        jz      .Lrownext

        .p2align 4
.Lsloop:
        addq    $8, %rdx                /* centre column of this element*/
        movsd   (%r8,%rdx),   %xmm0     /* center                       */
        movsd   -8(%r8,%rdx), %xmm1     /* left                         */
        movsd   8(%r8,%rdx),  %xmm2     /* right                        */
        movsd   (%r9,%rdx),   %xmm3     /* up                           */
        movsd   (%r10,%rdx),  %xmm4     /* down                         */
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0
        mulsd   %xmm7, %xmm0            /* * 0.2                        */
        movsd   %xmm0, (%rdi,%rdx)
        decq    %rax
        jnz     .Lsloop

.Lrownext:
        addq    %r11, %r8
        addq    %r11, %r9
        addq    %r11, %r10
        addq    %r11, %rdi
        decq    %rsi
        jnz     .Lrow

        /* next sweep works the other direction                        */
        movq    %r14, %rax
        movq    %r15, %r14
        movq    %rax, %r15
        decl    %ebp
        jnz     .Lsweep

        decq    %r12
        jnz     .Ltsteps

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
