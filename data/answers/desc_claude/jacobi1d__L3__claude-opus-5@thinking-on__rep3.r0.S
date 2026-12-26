/* call-id: 695073
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *  for (t = 0; t < tsteps; t++) {
 *      for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *      for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *  }
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Uses only SSE2/AVX/AVX2 encodings (no AVX-512, no FMA).
 */

        .section .rodata
        .p2align 5
.LC3:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .text

/* ------------------------------------------------------------------
 * STENCIL src, dst
 *
 *   for (i = 1; i < n-1; i++)
 *        dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
 *
 * Clobbers: rax, r9, r10, ymm0, ymm1, ymm2, ymm4, ymm5, ymm6
 * Inputs:   r8  = n-2  (number of interior points, >= 1)
 *           ymm3 = { 3.0, 3.0, 3.0, 3.0 }
 * ------------------------------------------------------------------ */
        .macro STENCIL src, dst
        mov     \src, %rax              /* p -> src[i-1], i starts at 1 */
        lea     8(\dst), %r9            /* q -> dst[i]                  */
        mov     %r8, %r10               /* k  = remaining elements      */

        cmp     $8, %r10
        jb      2f

        /* ---- main loop: 8 doubles (two 256-bit lanes) per iteration ---- */
        .p2align 4
1:
        vmovupd (%rax), %ymm0           /* src[i-1 .. i+2]   */
        vmovupd 8(%rax), %ymm1          /* src[i   .. i+3]   */
        vmovupd 16(%rax), %ymm2         /* src[i+1 .. i+4]   */
        vmovupd 32(%rax), %ymm4
        vmovupd 40(%rax), %ymm5
        vmovupd 48(%rax), %ymm6
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm4, %ymm4
        vdivpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm0, (%r9)
        vmovupd %ymm4, 32(%r9)
        add     $64, %rax
        add     $64, %r9
        sub     $8, %r10
        cmp     $8, %r10
        jae     1b

        /* ---- one 256-bit block (4 doubles) if available ---- */
2:
        cmp     $4, %r10
        jb      3f
        vmovupd (%rax), %ymm0
        vmovupd 8(%rax), %ymm1
        vmovupd 16(%rax), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        add     $32, %rax
        add     $32, %r9
        sub     $4, %r10

        /* ---- scalar remainder (0..3 elements) ---- */
3:
        test    %r10, %r10
        jz      4f
        .p2align 4
5:
        vmovsd  (%rax), %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vaddsd  16(%rax), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        add     $8, %rax
        add     $8, %r9
        dec     %r10
        jnz     5b
4:
        .endm

/* ------------------------------------------------------------------ */

        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        mov     %rsi, %r8
        sub     $2, %r8                 /* r8 = number of interior points */
        jle     .Lret                   /* nothing to do if n <= 2        */
        test    %rdi, %rdi
        jle     .Lret                   /* nothing to do if tsteps <= 0   */

        vmovapd .LC3(%rip), %ymm3       /* { 3.0, 3.0, 3.0, 3.0 }         */

        .p2align 4
.Louter:
        STENCIL %rdx, %rcx              /* B[i] <- avg of A neighbourhood */
        STENCIL %rcx, %rdx              /* A[i] <- avg of B neighbourhood */
        dec     %rdi
        jnz     .Louter

        vzeroupper
.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
