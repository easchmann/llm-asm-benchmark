/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *     rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Loops:
 *     for (t = 0; t < tsteps; t++) {
 *         for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *         for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 *     }
 *
 * A and B may not overlap, n >= 3, tsteps >= 1.  Only indices 1 .. n-2 are
 * written (the boundaries stay untouched).
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/*
 * HALF src, dst
 *
 *   for (i = 1; i < n-1; i++) dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
 *
 * Expects:  r14 = n,  ymm3 = [3.0 3.0 3.0 3.0]
 * Clobbers: rax, r8, r9, r10, r11, ymm0..ymm2 (== xmm0..xmm2)
 */
        .macro  HALF src, dst
        leaq    -2(%r14), %rax         /* rax = n-2 : #points to update        */
        movq    %rax, %r8
        shrq    $2, %r8                /* r8 = (n-2)/4 : full AVX2 groups      */
        andq    $3, %rax               /* rax = (n-2)%4 : scalar tail          */

        testq   %r8, %r8
        jz      .Lsc\@

        xorl    %r9d, %r9d             /* byte offset, advanced by 32          */
        movq    %r8, %r11              /* group counter (r8 kept for the tail) */
        .p2align 4
.Lvec\@:
        /* i0 = 1 + 4*(group).  Loads cover src[i0-1 .. i0+2], etc.          */
        vmovupd (\src, %r9), %ymm0     /* src[i0-1 .. i0+2]                    */
        vmovupd 8(\src, %r9), %ymm1    /* src[i0   .. i0+3]                    */
        vmovupd 16(\src, %r9), %ymm2   /* src[i0+1 .. i0+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0    /* (a[i-1] + a[i]) per lane             */
        vaddpd  %ymm2, %ymm0, %ymm0    /*   + a[i+1]                           */
        vdivpd  %ymm3, %ymm0, %ymm0    /* exact IEEE division by 3.0           */
        vmovupd %ymm0, 8(\dst, %r9)    /* dst[i0 .. i0+3]                      */
        addq    $32, %r9
        decq    %r11
        jnz     .Lvec\@

.Lsc\@:
        testq   %rax, %rax
        jz      .Ldn\@
        leaq    1(,%r8,4), %r10        /* first scalar index = 4*groups + 1    */
.Lsloop\@:
        vmovsd  -8(\src, %r10, 8), %xmm0
        vmovsd  (\src, %r10, 8), %xmm1
        vmovsd  8(\src, %r10, 8), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (\dst, %r10, 8)
        addq    $1, %r10
        decq    %rax
        jnz     .Lsloop\@
.Ldn\@:
        .endm


jacobi1d:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12             /* r12 = A                              */
        movq    %rcx, %r13             /* r13 = B                              */
        movq    %rsi, %r14             /* r14 = n                              */
        movq    %rdi, %r15             /* r15 = tsteps                         */

        vbroadcastsd .LC0(%rip), %ymm3 /* ymm3 = [3.0 3.0 3.0 3.0]             */

        testq   %r15, %r15
        jle     .Lexit

        .p2align 4
.Lt:
        HALF    %r12, %r13             /* B[i] = (A[i-1]+A[i]+A[i+1])/3        */
        HALF    %r13, %r12             /* A[i] = (B[i-1]+B[i]+B[i+1])/3        */
        decq    %r15
        jnz     .Lt

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC0:
        .double 3.0
