/* jacobi1d.S — Jacobi 1D stencil, two update phases per timestep.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Per timestep:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * Elements 0 and n-1 of both arrays are never written.
 * Uses AVX (256-bit) with an 8-byte aligned constant; no AVX-512.
 */

    .text

/* JSTENCIL src, dst
 * r8 = m = n - 2 (number of interior elements)
 * Computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1..m.
 * Clobbers ymm0-2, xmm0, r9-r11.
 */
.macro JSTENCIL src, dst
    movq    %r8, %r11
    shr     $2, %r11               /* r11 = number of 4-wide vector blocks */
    test    %r11, %r11
    jz      .Ltail\@
    xorl    %r10d, %r10d           /* r10 = sliding offset in doubles */
.Lvloop\@:
    vmovupd (\src,%r10,8), %ymm0    /* src[i-1 .. i+2] */
    vmovupd 8(\src,%r10,8), %ymm1   /* src[i   .. i+3] */
    vmovupd 16(\src,%r10,8), %ymm2  /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  three(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 8(\dst,%r10,8)   /* dst[i .. i+3] */
    addq    $4, %r10
    decq    %r11
    jnz     .Lvloop\@
.Ltail\@:
    movq    %r8, %r10
    andl    $3, %r10d              /* r10 = m % 4 remaining elements */
    jz      .Ldone\@
    movq    %r8, %r11
    subq    %r10, %r11
    incq    %r11                   /* r11 = first tail output index */
.Lsloop\@:
    movsd   -8(\src,%r11,8), %xmm0
    addsd   (\src,%r11,8), %xmm0
    addsd   8(\src,%r11,8), %xmm0
    divsd   three(%rip), %xmm0
    movsd   %xmm0, (\dst,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .Lsloop\@
.Ldone\@:
.endm

    .section .rodata
    .balign 32
three:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text
    .balign 16
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    leaq    -2(%rsi), %r8          /* r8 = m = n - 2 interior elements */
.Ltimestep:
    JSTENCIL %rdx, %rcx            /* B[1..m] <- f(A) */
    JSTENCIL %rcx, %rdx            /* A[1..m] <- f(B) */
    decq    %rdi
    jnz     .Ltimestep
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
