/* jacobi1d: 3-point Jacobi stencil, AVX implementation
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3;
 * }
 *
 * call-id: 438227
 */

        .section .rodata
        .align 8
.LC3:
        .quad   0x4008000000000000      /* 3.0 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* ---------------------------------------------------------------------------
 * One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3  for 1 <= i <= n-2
 *
 * Clobbers: rax, r10, r11, ymm0, ymm1, ymm2
 * Uses:     rsi = n, ymm3 = {3.0,3.0,3.0,3.0}
 *
 * r10 counts from 0; element index i = r10 + 1, so the three input vectors
 * live at offsets 0, 8, 16 from (src + 8*r10) and the output at offset 8.
 * -------------------------------------------------------------------------*/
        .macro  STENCIL src, dst
        movq    %rsi, %rax              /* n                       */
        subq    $2, %rax                /* m = n-2 interior points */
        xorl    %r10d, %r10d            /* running offset          */
        movq    %rax, %r11
        shrq    $2, %r11                /* m / 4  vector iterations */
        je      2f
        .align  16
1:
        vmovupd (\src,%r10,8), %ymm0            /* src[i-1 .. i+2] */
        vmovupd 8(\src,%r10,8), %ymm1           /* src[i   .. i+3] */
        vmovupd 16(\src,%r10,8), %ymm2          /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%r10,8)           /* dst[i .. i+3]   */
        addq    $4, %r10
        decq    %r11
        jne     1b
2:
        andq    $3, %rax                /* m % 4  leftover points  */
        je      4f
        .align  16
3:
        vmovsd  (\src,%r10,8), %xmm0
        vaddsd  8(\src,%r10,8), %xmm0, %xmm0
        vaddsd  16(\src,%r10,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%r10,8)
        incq    %r10
        decq    %rax
        jne     3b
4:
        .endm

jacobi1d:
        testq   %rdi, %rdi
        jle     .Ldone                  /* tsteps <= 0 : nothing to do */
        cmpq    $3, %rsi
        jl      .Ldone                  /* n < 3 : no interior points  */

        vbroadcastsd .LC3(%rip), %ymm3  /* divisor 3.0 in all lanes    */

        .align  16
.Louter:
        STENCIL %rdx, %rcx              /* B <- stencil(A) */
        STENCIL %rcx, %rdx              /* A <- stencil(B) */
        decq    %rdi
        jne     .Louter

        vzeroupper
.Ldone:
        ret

        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
