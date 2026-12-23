/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * A and B never overlap, so each sweep can read the source and write the
 * destination directly.  Each sweep is done with 4-wide AVX (unaligned)
 * loads of three consecutive windows and a real division by 3.0 so the
 * results are bit-identical to the C code ((a+b)+c is summed left to
 * right in the very same order).  The remaining (n-2) % 4 elements are
 * handled with scalar SSE code.
 *
 * Memory accesses used by a vector covering indices i..i+3 are
 * src[i-1 .. i+4] and dst[i .. i+3]; the largest source index touched is
 * i+4 <= n-1 whenever i+3 <= n-2, so nothing ever leaves the arrays.
 */

        .text

/* ------------------------------------------------------------------ *
 * SWEEP SRC DST :  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0,
 *                  for i = 1 .. n-2.
 * Uses: rdi, rsi, rax, rcx, r8, ymm0-2, xmm0, ymm8, xmm9
 * ------------------------------------------------------------------ */
        .macro  SWEEP SRC DST
        leaq     8(\SRC), %rdi          /* rdi = &src[1]        */
        leaq     8(\DST), %r8           /* r8  = &dst[1]        */
        movq     %r12, %rsi
        subq     $2, %rsi               /* rsi = n - 2 (# of updated elements) */
        movq     %rsi, %rax
        shrq     $2, %rax               /* whole 4-wide iterations    */
        testq    %rax, %rax
        jz       2f
        .p2align 4
1:
        vmovupd  -8(%rdi), %ymm0        /* src[i-1 .. i+2]      */
        vmovupd    (%rdi), %ymm1        /* src[i   .. i+3]      */
        vmovupd   8(%rdi), %ymm2        /* src[i+1 .. i+4]      */
        vaddpd   %ymm1, %ymm0, %ymm0    /* src[i-1]+src[i]      */
        vaddpd   %ymm2, %ymm0, %ymm0    /* + src[i+1]           */
        vdivpd   %ymm8, %ymm0, %ymm0    /* / 3.0                */
        vmovupd  %ymm0, (%r8)           /* dst[i .. i+3]        */
        addq     $32, %rdi
        addq     $32, %r8
        decq     %rax
        jnz      1b
2:
        andq     $3, %rsi               /* (n-2) & 3 rest elements */
        jz       4f
        .p2align 4
3:
        vmovsd   -8(%rdi), %xmm0
        vaddsd     (%rdi), %xmm0, %xmm0
        vaddsd    8(%rdi), %xmm0, %xmm0
        vdivsd   %xmm9, %xmm0, %xmm0
        vmovsd   %xmm0, (%r8)
        addq     $8, %rdi
        addq     $8, %r8
        decq     %rsi
        jnz      3b
4:
        .endm

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* tsteps  */
        movq    %rsi, %r12              /* n       */
        movq    %rdx, %r13              /* A       */
        movq    %rcx, %r14              /* B       */

        /* constants */
        vbroadcastsd Lthree(%rip), %ymm8   /* {3.0, 3.0, 3.0, 3.0} */
        vmovsd       Lthree(%rip), %xmm9   /* 3.0 */

        testq   %r15, %r15
        jle     .Ldone

        .p2align 4
.Ltsteps:
        SWEEP   %r13, %r14              /* B[i] from A            */
        SWEEP   %r14, %r13              /* A[i] from B            */
        decq    %r15
        jnz     .Ltsteps

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
