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
 * call-id: 871194
 */

    .section .rodata
    .align 8
.LC_three:
    .double 3.0

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3, i = 1 .. n-2
 *
 * Indexing: j = i-1 runs over [0, count), count = n-2.
 *   source operands are at (j+0), (j+1), (j+2) elements
 *   destination is at (j+1) elements
 *
 * Clobbers: r10 (j), r11 (limit), ymm0..ymm3
 * Uses:     r8  = count, ymm15 = { 3.0, 3.0, 3.0, 3.0 }
 */
    .macro SWEEP s, d
    xorq    %r10, %r10              /* j = 0 */
    movq    %r8, %r11
    subq    $8, %r11                /* limit for 8-wide body */
    js      .L4chk\@                /* count < 8 */

    .align 16
.L8loop\@:
    vmovupd (\s,%r10,8), %ymm0
    vmovupd 32(\s,%r10,8), %ymm1
    vaddpd  8(\s,%r10,8), %ymm0, %ymm0
    vaddpd  40(\s,%r10,8), %ymm1, %ymm1
    vaddpd  16(\s,%r10,8), %ymm0, %ymm0
    vaddpd  48(\s,%r10,8), %ymm1, %ymm1
    vdivpd  %ymm15, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, 8(\d,%r10,8)
    vmovupd %ymm1, 40(\d,%r10,8)
    addq    $8, %r10
    cmpq    %r11, %r10
    jle     .L8loop\@

.L4chk\@:
    movq    %r8, %r11
    subq    $4, %r11                /* limit for 4-wide body */
    cmpq    %r11, %r10
    jg      .Lscal\@

    .align 16
.L4loop\@:
    vmovupd (\s,%r10,8), %ymm0
    vaddpd  8(\s,%r10,8), %ymm0, %ymm0
    vaddpd  16(\s,%r10,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(\d,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jle     .L4loop\@

.Lscal\@:
    cmpq    %r8, %r10
    jge     .Lsdone\@

    .align 16
.Lsloop\@:
    vmovsd  (\s,%r10,8), %xmm0
    vaddsd  8(\s,%r10,8), %xmm0, %xmm0
    vaddsd  16(\s,%r10,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(\d,%r10,8)
    addq    $1, %r10
    cmpq    %r8, %r10
    jl      .Lsloop\@

.Lsdone\@:
    .endm


jacobi1d:
    movq    %rsi, %r8
    subq    $2, %r8                 /* count = n - 2 interior points */
    jle     .Lret                   /* nothing to do */
    testq   %rdi, %rdi
    jle     .Lret                   /* no timesteps */

    vbroadcastsd .LC_three(%rip), %ymm15

    .align 16
.Louter:
    SWEEP   %rdx, %rcx              /* B[i] <- stencil(A) */
    SWEEP   %rcx, %rdx              /* A[i] <- stencil(B) */
    decq    %rdi
    jnz     .Louter

    vzeroupper
.Lret:
    ret

    .size   jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
