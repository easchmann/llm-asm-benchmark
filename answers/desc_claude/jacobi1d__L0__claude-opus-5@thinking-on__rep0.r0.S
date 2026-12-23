/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * The summation order ((x[i-1] + x[i]) + x[i+1]) and the true division by
 * 3.0 are preserved, so the result is bit-identical to the C code.
 */

        .section .rodata
        .align 8
.LC3:   .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* ---------------------------------------------------------------------
 * STENCIL src, dst
 *   r10 = count = n-2   (number of interior points, >= 1)
 *   clobbers rax, r11, ymm0, ymm1, ymm2
 *   ymm3 must hold { 3.0, 3.0, 3.0, 3.0 }
 *
 *   rax runs 0 .. count-1 and corresponds to array index i = rax+1,
 *   so the three loads live at offsets 0, 8, 16 from src+8*rax and the
 *   store at offset 8 from dst+8*rax.
 * ------------------------------------------------------------------- */
        .macro  STENCIL src, dst
        xorq    %rax, %rax
        leaq    -4(%r10), %r11          /* last vector start index */
        cmpq    %r11, %rax
        jg      2f                      /* fewer than 4 elements */
1:
        vmovupd   (\src,%rax,8), %ymm0          /* x[i-1] */
        vmovupd  8(\src,%rax,8), %ymm1          /* x[i]   */
        vmovupd 16(\src,%rax,8), %ymm2          /* x[i+1] */
        vaddpd  %ymm1, %ymm0, %ymm0             /* (x[i-1]+x[i]) */
        vaddpd  %ymm2, %ymm0, %ymm0             /* + x[i+1]      */
        vdivpd  %ymm3, %ymm0, %ymm0             /* / 3.0         */
        vmovupd %ymm0, 8(\dst,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jle     1b
2:
        cmpq    %r10, %rax
        jge     4f
3:
        vmovsd    (\src,%rax,8), %xmm0
        vaddsd   8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        incq    %rax
        cmpq    %r10, %rax
        jl      3b
4:
        .endm

jacobi1d:
        .cfi_startproc
        testq   %rdi, %rdi
        jle     .Lret                   /* tsteps <= 0 : nothing to do */
        movq    %rsi, %r10
        subq    $2, %r10                /* count = n - 2 */
        jle     .Lret                   /* n < 3 : no interior points */

        vbroadcastsd .LC3(%rip), %ymm3  /* ymm3 = {3.0,3.0,3.0,3.0} */

.Ltloop:
        STENCIL %rdx, %rcx              /* B[1..n-2] from A */
        STENCIL %rcx, %rdx              /* A[1..n-2] from B */
        decq    %rdi
        jnz     .Ltloop

        vzeroupper
.Lret:
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
