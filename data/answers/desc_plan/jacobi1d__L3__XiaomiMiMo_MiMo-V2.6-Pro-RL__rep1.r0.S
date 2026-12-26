/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Repeat 2*tsteps stencil sweeps, alternating dst/src:
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
 * Elements 0 and n-1 of both arrays are never written (fixed boundaries).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* defensive guards: n >= 3 and tsteps >= 1 */
        cmpq    $3, %rsi
        jl      .Lepilogue
        cmpq    $1, %rdi
        jl      .Lepilogue

        leaq    -2(%rsi), %r14          /* r14 = m = n - 2 (interior count)        */
        leaq    (%rdi,%rdi), %rbx       /* rbx = 2 * tsteps (number of sweeps)     */
        movq    %rdx, %r12              /* r12 = src = &A[0]                       */
        movq    %rcx, %r13              /* r13 = dst = &B[0]                       */

        movq    %r14, %r10
        shrq    $2, %r10                /* r10 = m >> 2  (vector iters per sweep)  */
        movq    %r14, %r11
        andq    $-4, %r11
        shlq    $3, %r11                /* r11 = 8*(m & ~3)  (tail byte offset)    */

        /* constants: 3.0 in every vector lane and in a scalar register */
        vmovupd .Lthree4(%rip), %ymm15
        vmovsd  .Lthree(%rip), %xmm13

        .p2align 4
.Lsweep:
        movq    %r10, %rcx              /* vector iteration counter                */
        leaq    8(%r12), %r8            /* r8  = &src[1]                           */
        leaq    8(%r13), %r9            /* r9  = &dst[1]                           */
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lvec:                                  /* i = the index loaded into r9            */
        vmovupd -8(%r8), %ymm0          /* src[i-1 .. i+2]                         */
        vmovupd  (%r8), %ymm1           /* src[i   .. i+3]                         */
        vmovupd  8(%r8), %ymm2          /* src[i+1 .. i+4]                         */
        vaddpd   %ymm1, %ymm0, %ymm0    /* (src[i-1] + src[i]) ...                 */
        vaddpd   %ymm2, %ymm0, %ymm0    /*      ... + src[i+1]                     */
        vdivpd   %ymm15, %ymm0, %ymm0   /* / 3.0                                   */
        vmovupd  %ymm0, (%r9)           /* dst[i .. i+3]                           */
        addq     $32, %r8
        addq     $32, %r9
        decq     %rcx
        jnz      .Lvec

.Ltail:
        movq     %r14, %rax
        andq     $3, %rax               /* r = (n-2) & 3 leftover elements         */
        jz       .Lswap
        leaq     (%r12,%r11), %rdx      /* rdx = &src[i_s - 1]                     */
        leaq     8(%r13,%r11), %rdi     /* rdi = &dst[i_s]                         */
.Ltail_loop:
        vmovsd   (%rdx), %xmm0          /* src[i-1]                                */
        vaddsd   8(%rdx), %xmm0, %xmm0  /*      + src[i]                           */
        vaddsd   16(%rdx), %xmm0, %xmm0 /*      + src[i+1]                         */
        vdivsd   %xmm13, %xmm0, %xmm0   /* / 3.0                                   */
        vmovsd   %xmm0, (%rdi)          /* dst[i]                                  */
        addq     $8, %rdx
        addq     $8, %rdi
        decq     %rax
        jnz      .Ltail_loop

.Lswap:
        xchgq    %r12, %r13             /* swap src and dst roles                  */
        decq     %rbx
        jnz      .Lsweep

.Lepilogue:
        vzeroupper                      /* avoid SSE<->AVX transition penalties    */
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbx
        ret
        .size    jacobi1d, .-jacobi1d


        .section .rodata
        .p2align 5
.Lthree4:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .p2align 3
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
