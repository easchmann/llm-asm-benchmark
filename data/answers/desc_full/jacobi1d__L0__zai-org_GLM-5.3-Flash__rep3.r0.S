/* jacobi1d: 2D stencil sweep, 4-wide AVX vectorization with scalar remainder.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Vector loop processes i..i+3 per iteration; it is entered only while
 * i+3 <= n-2  (i.e. i <= n-5), so the highest elements touched are
 * src[n-1] (read) and dst[n-2] (write) -- always in bounds.
 * Remaining elements are done one at a time in the scalar loop.
 */

    .section .rodata
    .align 16
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/* STENCIL src, dst : dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0, i = 1..n-2
 * Uses: %rax (index), %r8 = n-2, %r9 = n-5, %ymm0-2, %ymm5 (tail of 3.0)  */
.macro STENCIL src, dst
    movq    $1, %rax                /* i = 1 */
    cmpq    %r9, %rax
    jg      9f                      /* no room for a full vector */
.Lvec\@:
    vmovupd -8(\src,%rax,8), %ymm0  /* src[i-1 .. i+2] */
    vmovupd (\src,%rax,8),   %ymm1  /* src[i   .. i+3] */
    vmovupd 8(\src,%rax,8),  %ymm2  /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm5, %ymm0, %ymm0     /* divide by 3.0 (exact IEEE division) */
    vmovupd %ymm0, (\dst,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jle     .Lvec\@
9:
    cmpq    %r8, %rax               /* i > n-2 ? */
    jg      8f
.Lsc\@:
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8),  %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0     /* %xmm5 is read-only source: upper
                                       lanes of %ymm5 remain intact */
    vmovsd  %xmm0, (\dst,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jle     .Lsc\@
8:
.endm

jacobi1d:
    movq    %rsi, %r8
    subq    $2, %r8                 /* %r8  = n-2 : scalar loop bound   */
    movq    %rsi, %r9
    subq    $5, %r9                 /* %r9  = n-5 : vector loop bound   */
    vbroadcastsd .Lthree(%rip), %ymm5
    movq    %rdi, %r11              /* timestep counter */
.Ltime_loop:
    STENCIL %rdx, %rcx              /* B[i] = (A[i-1]+A[i]+A[i+1]) / 3  */
    STENCIL %rcx, %rdx              /* A[i] = (B[i-1]+B[i]+B[i+1]) / 3  */
    decq    %r11
    jne     .Ltime_loop
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
