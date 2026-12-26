/*
 *  void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *  for (long t = 0; t < tsteps; t++) {
 *      for (long i = 1; i < n - 1; i++)
 *          B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *      for (long i = 1; i < n - 1; i++)
 *          A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *  }
 *
 *  System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *  AVX/AVX2 only (no AVX-512), no external calls.
 *
 *  Register map (kept for the whole function):
 *      r11 = remaining tsteps
 *      r8  = n
 *      r9  = A     (pointer)
 *      r10 = B     (pointer)
 *      ymm7 = {3.0, 3.0, 3.0, 3.0}
 *
 *  Each half step is done with 4-wide vector batches (unrolled over the
 *  inner dimension) followed by a scalar tail of at most 3 elements.
 *  Summation order and the division by 3.0 match the scalar C code
 *  exactly:  ((x0 + x1) + x2) / 3.0.
 */

        .text

/* ------------------------------------------------------------------
 * STENCIL_BODY %SRC, %DST
 *
 *   for (i = 1; i <= n-2; i++) DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0;
 *
 *   SRC / DST must be register operands such as %r9 / %r10.
 *
 *   Vectorised version of one batch (4 outputs, starting at i = 1 + 4j):
 *       s0 = SRC[4j+0 .. 4j+3]
 *       s1 = SRC[4j+1 .. 4j+4]
 *       s2 = SRC[4j+2 .. 4j+5]
 *       result[l] = s0[l] + s1[l] + s2[l] = SRC[k] + SRC[k+1] + SRC[k+2]
 *   with k = 4j + l.  The largest index ever read is (n-2)+1 = n-1,
 *   the smallest is 0, so no out-of-bounds access occurs.
 *
 *   Clobbers: rax, rcx, rdx, rsi, rdi, ymm0-2 / xmm0-2
 *   Preserved: r8, r9, r10, r11, ymm7
 * ------------------------------------------------------------------ */
        .macro  STENCIL_BODY SRC, DST

        movq    %r8, %rcx
        subq    $2, %rcx                /* rcx = total elements = n-2        */
        movq    %rcx, %rax
        shrq    $2, %rax                /* rax = full 4-wide batches         */
        andq    $3, %rcx                /* rcx = scalar tail count (0..3)    */

        movq    \SRC, %rdi              /* read  ptr -> SRC[4j]              */
        leaq    8(\DST), %rsi           /* write ptr -> DST[1 + 4j]          */

        testq   %rax, %rax
        jz      3f

        movq    %rax, %rdx
1:
        vmovupd  0(%rdi), %ymm0         /* SRC[4j+0] .. SRC[4j+3]            */
        vmovupd  8(%rdi), %ymm1         /* SRC[4j+1] .. SRC[4j+4]            */
        vmovupd 16(%rdi), %ymm2         /* SRC[4j+2] .. SRC[4j+5]            */
        vaddpd   %ymm1, %ymm0, %ymm0    /* (x0 + x1)                         */
        vaddpd   %ymm2, %ymm0, %ymm0    /* (x0 + x1) + x2                    */
        vdivpd   %ymm7, %ymm0, %ymm0    /* / 3.0                             */
        vmovupd  %ymm0, 0(%rsi)         /* DST[1+4j] .. DST[4+4j]            */
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rdx
        jnz     1b

3:
        testq   %rcx, %rcx
        jz      4f
2:
        vmovsd  0(%rdi), %xmm0
        vmovsd  8(%rdi), %xmm1
        vmovsd 16(%rdi), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     2b
4:
        .endm

/* ------------------------------------------------------------------ */

        .section        .rodata
        .p2align 5
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        movq    %rdi, %r11              /* tsteps                            */
        movq    %rsi, %r8               /* n                                 */
        movq    %rdx, %r9               /* A                                 */
        movq    %rcx, %r10              /* B                                 */

        cmpq    $3, %r8                 /* nothing to write for n < 3        */
        jl      .Ldone
        testq   %r11, %r11
        jle     .Ldone

        vmovupd .Lthree(%rip), %ymm7    /* ymm7 = {3,3,3,3}                  */

.Ltloop:
        /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 , i = 1 .. n-2            */
        STENCIL_BODY %r9, %r10

        /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 , i = 1 .. n-2            */
        /* (B[0] and B[n-1] are never written, so the fixed boundary      */
        /*  values are used here just like in the scalar code.)           */
        STENCIL_BODY %r10, %r9

        decq    %r11
        jnz     .Ltloop

        vzeroupper
.Ldone:
        ret

        .size   jacobi1d, .-jacobi1d
