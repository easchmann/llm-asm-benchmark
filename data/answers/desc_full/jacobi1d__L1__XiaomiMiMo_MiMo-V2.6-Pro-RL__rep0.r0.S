/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * SysV AMD64 ABI:  tsteps = %rdi,  n = %rsi,  A = %rdx,  B = %rcx
 *
 * repeat tsteps times:
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * A and B are both inputs and outputs; only elements 1..n-2 are written
 * (elements 0 and n-1 are fixed boundary values).  Processing is done with
 * AVX2 packed-double vectors (4 results per iteration), with the first and
 * up to 3 remaining interior points handled with scalar code.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux.  Uses only AVX/AVX2 (no AVX-512).
 */

        .text
        .p2align 4

/* ------------------------------------------------------------------
 * jacobi_pass: one directional sweep
 *
 *   %rsi = base of the read-only source array
 *   %rdi = base of the destination array
 *   %r14 = n
 *   %ymm15 / %xmm15 = 3.0 (every lane)
 *
 *   for i = 1 .. n-2:  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
 *
 * Clobbers: %rax, %r8, %r9, %r10, %ymm0-2, %xmm0, flags
 * ------------------------------------------------------------------ */
        .macro  jacobi_pass

        /* ---- scalar prologue: i = 1 (n >= 3 so it always exists) ---- */
        vmovsd   0(%rsi), %xmm0
        vaddsd   8(%rsi), %xmm0, %xmm0
        vaddsd  16(%rsi), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rdi)

        movq    $2, %r9                    /* i   = 2                */
        leaq   -1(%r14), %r10              /* end = n-1 (exclusive)  */

        /* ---- how many full 4-wide chunks fit? ----
         * a chunk starting at i0 writes i0..i0+3 and reads i0-1..i0+4,
         * so it is legal iff i0 <= n-5.  Starting at i0 = 2 we get
         * chunks = (n-7)/4 + 1 = ((n-5)-2)/4 + 1, zero if n < 7.       */
        leaq   -5(%r14), %rax              /* n-5                    */
        cmpq    $2, %rax
        jl      .Lvend_\@
        subq    $2, %rax                   /* >= 0 here              */
        shrq    $2, %rax
        incq    %rax
        movq    %rax, %r8                  /* chunk counter          */

        .p2align 4
.Lvloop_\@:
        leaq   -8(%rsi,%r9,8), %rax        /* &src[i-1]              */
        vmovupd  0(%rax), %ymm0            /* src[i-1 .. i+2]        */
        vmovupd  8(%rax), %ymm1            /* src[i   .. i+3]        */
        vmovupd 16(%rax), %ymm2            /* src[i+1 .. i+4]        */
        vaddpd  %ymm1, %ymm0, %ymm0        /* left assoc: (a+b)      */
        vaddpd  %ymm2, %ymm0, %ymm0        /*            (a+b)+c     */
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%r9,8)        /* dst[i .. i+3]          */
        addq    $4, %r9
        decq    %r8
        jnz     .Lvloop_\@

.Lvend_\@:
        /* ---- scalar tail: i .. n-2 ---- */
        cmpq    %r10, %r9
        jge     .Ldone_\@

        .p2align 4
.Ltail_\@:
        leaq   -8(%rsi,%r9,8), %rax        /* &src[i-1]              */
        vmovsd   0(%rax), %xmm0
        vaddsd   8(%rax), %xmm0, %xmm0
        vaddsd  16(%rax), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%r9,8)        /* dst[i]                 */
        incq    %r9
        cmpq    %r10, %r9
        jl      .Ltail_\@

.Ldone_\@:
        .endm


        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                 /* tsteps                  */
        movq    %rsi, %r14                 /* n                       */
        movq    %rdx, %r12                 /* A                       */
        movq    %rcx, %r13                 /* B                       */

        cmpq    $3, %r14                   /* nothing to do if n < 3  */
        jl      .Lfinish
        testq   %r15, %r15                 /* nothing to do if tsteps <= 0 */
        jle     .Lfinish

        vbroadcastsd .LC0(%rip), %ymm15    /* 3.0 in every lane       */

        .p2align 4
.Ltstep:
        movq    %r12, %rsi                 /* src = A                 */
        movq    %r13, %rdi                 /* dst = B                 */
        jacobi_pass                        /* B[i] <- f(A)            */

        movq    %r13, %rsi                 /* src = B                 */
        movq    %r12, %rdi                 /* dst = A                 */
        jacobi_pass                        /* A[i] <- f(B)            */

        decq    %r15
        jnz     .Ltstep

.Lfinish:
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

        .section .note.GNU-stack,"",@progbits
