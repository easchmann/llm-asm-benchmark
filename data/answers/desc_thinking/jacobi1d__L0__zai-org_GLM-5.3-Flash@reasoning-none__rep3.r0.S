/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (long t = 0; t < tsteps; t++) {
 *     for (long i = 1; i < n - 1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (long i = 1; i < n - 1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * System V AMD64:  tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx.
 * Elements 0 and n-1 are never written (fixed boundaries).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/*
 * stencil SRC, DST:
 *   DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0   for i = 1 .. n-2
 *
 *   n stays in %rsi (preserved); %ymm15 holds {3.0,3.0,3.0,3.0}.
 *   Clobbers %rax, %r8, %r9, %ymm0-%ymm2 (and %xmm0).
 *
 *   Vector part: 4 outputs per iteration.  With q = (i-1)*8:
 *     (%SRC, q)    -> SRC[i-1 .. i+2]
 *     8(%SRC, q)   -> SRC[i   .. i+3]
 *     16(%SRC, q)  -> SRC[i+1 .. i+4]
 *     8(%DST, q)   -> DST[i   .. i+3]
 *   Scalar tail handles the remaining 1..3 outputs one at a time.
 */
        .macro  stencil src, dst
        movq    %rsi, %rax
        subq    $2, %rax                /* m = n - 2 interior outputs        */
        movq    %rax, %r8
        andq    $-4, %r8                /* outputs done by vector code       */
        shlq    $3, %r8                 /* ... as a byte count (q end)       */
        xorl    %r9d, %r9d              /* q = (i-1)*8, starts at first output */
        .p2align 4
.Lvec\@:
        cmpq    %r8, %r9
        jae     .Ltail\@
        vmovupd   (%\src,%r9), %ymm0    /* SRC[i-1 .. i+2] */
        vmovupd  8(%\src,%r9), %ymm1    /* SRC[i   .. i+3] */
        vmovupd 16(%\src,%r9), %ymm2    /* SRC[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (A[i-1] + A[i])        */
        vaddpd  %ymm0, %ymm2, %ymm0     /* + A[i+1]               */
        vdivpd  %ymm15, %ymm0, %ymm0    /* / 3.0                  */
        vmovupd %ymm0, 8(%\dst,%r9)     /* DST[i .. i+3] */
        addq    $32, %r9
        jmp     .Lvec\@
.Ltail\@:
        shlq    $3, %rax                /* 8*m = end of interior */
        .p2align 4
.Lsc\@:
        cmpq    %rax, %r9
        jae     .Ldone\@
        vmovsd    (%\src,%r9), %xmm0    /* SRC[i-1] */
        vaddsd  8(%\src,%r9), %xmm0, %xmm0
        vaddsd  16(%\src,%r9), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%\dst,%r9)     /* DST[i] */
        addq    $8, %r9
        jmp     .Lsc\@
.Ldone\@:
        .endm

        .p2align 5
jacobi1d:
        /* %ymm15 = { 3.0, 3.0, 3.0, 3.0 } */
        vmovupd .LCthree(%rip), %ymm15

        testq   %rdi, %rdi              /* no time steps -> nothing to do */
        jle     .Lret
.Ltime_loop:
        stencil %rdx, %rcx              /* B[1..n-2] = (A[i-1]+A[i]+A[i+1])/3 */
        stencil %rcx, %rdx              /* A[1..n-2] = (B[i-1]+B[i]+B[i+1])/3 */
        decq    %rdi
        jne     .Ltime_loop
.Lret:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .p2align 5
.LCthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
