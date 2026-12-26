# =============================================================================
#  void jacobi1d(long tsteps, long n, double *A, double *B)
#
#  1-D Jacobi stencil (3-point average), tsteps sweeps:
#
#      for (t = 0; t < tsteps; t++) {
#          for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#          for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#      }
#
#  System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
#  Both inner sweeps apply the identical stencil; the second one reads the
#  array written by the first one.  Only interior elements 1..n-2 of both
#  arrays are written; elements 0 and n-1 stay untouched.
#
#  Vectorization: with m = n - 2 interior elements, whole chunks of 4 are
#  done with 256-bit AVX, followed by a scalar remainder of m % 4 elements.
#  A chunk starting at index i0 is fed by three unaligned loads covering
#  src[i0-1..i0+2], src[i0..i0+3], src[i0+1..i0+4]; this never leaves
#  [src[0] .. src[n-1]] because chunks only start while i0 + 3 <= n - 2.
#  The FP ops follow the exact order/rounding of the C expression
#  (two adds, then a true division by 3.0), so results are bit-identical
#  to the scalar C code.
#
#  Only caller-saved registers are clobbered (rax, rcx, rdx, rsi, rdi,
#  r8-r11, xmm/ymm0-3); no stack frame is needed and no calls are made.
# =============================================================================

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* m = n - 2 interior elements (m >= 1) */
        leaq    -2(%rsi), %r8
        movq    %r8, %r9
        shrq    $2, %r9                 /* %r9  = m / 4 : vector chunks    */
        movq    %r8, %r11
        andq    $3, %r11                /* %r11 = m % 4 : scalar remainder */
        /* %ymm3 = { 3.0, 3.0, 3.0, 3.0 } (low lane serves the scalar path) */
        vmovapd .LC0(%rip), %ymm3

.Lt_loop:                               /* ========== one time step ========== */
        movl    $2, %r10d               /* two stencil passes per time step   */

.Lpass_loop:
        /* invariant: %rdx = src array, %rcx = dst array */
        movq    %rdx, %rax              /* %rax = &src[i-1], first i = 1 */
        leaq    8(%rcx), %rsi           /* %rsi = &dst[1]                */

        /* ---- vector part: chunks of 4 interior elements ---- */
        movq    %r9, %r8
        testq   %r8, %r8
        jz      .Ltail
        .p2align 4
.Lvec:
        vmovupd (%rax), %ymm0           /* lanes: src[i-1 .. i+2] */
        vaddpd  8(%rax), %ymm0, %ymm0   /* +     src[i   .. i+3]  */
        vaddpd  16(%rax), %ymm0, %ymm0  /* +     src[i+1 .. i+4]  */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                  */
        vmovupd %ymm0, (%rsi)
        addq    $32, %rax
        addq    $32, %rsi
        decq    %r8
        jnz     .Lvec

        /* ---- scalar tail: remaining (m % 4) elements ---- */
.Ltail:
        movq    %r11, %r8
        testq   %r8, %r8
        jz      .Lpass_end
        .p2align 4
.Lscalar:
        vmovsd  (%rax), %xmm0           /* src[i-1]   */
        vaddsd  8(%rax), %xmm0, %xmm0   /* + src[i]   */
        vaddsd  16(%rax), %xmm0, %xmm0  /* + src[i+1] */
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0      */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rax
        addq    $8, %rsi
        decq    %r8
        jnz     .Lscalar

.Lpass_end:
        xchgq   %rdx, %rcx              /* swap (src,dst): (A,B) -> (B,A) -> (A,B) */
        decl    %r10d
        jnz     .Lpass_loop

        decq    %rdi                    /* next time step */
        jnz     .Lt_loop
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC0:
        .double 3.0, 3.0, 3.0, 3.0
