    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* ------------------------------------------------------------------
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *     for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both arrays are never written.
 *
 * The division by three is done with a true divide (vdivpd/vdivsd)
 * rather than a multiply by a reciprocal, since 1/3 is not exactly
 * representable in binary floating point and a reciprocal multiply
 * would not reproduce the specified results bit for bit.
 * ------------------------------------------------------------------ */

/* One stencil sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
 * for i = 1 .. n-2.
 *
 *   \src : register holding the source base pointer
 *   \dst : register holding the destination base pointer
 *
 * Inputs:  %r8   = m = n - 2  (number of interior points, >= 1)
 *          %ymm2 = { 3.0, 3.0, 3.0, 3.0 }
 * Clobbers: %r9 (index j), %r10, %r11, %ymm0
 */
.macro SWEEP src, dst
    xorq    %r9, %r9                /* j = 0  (writes dst[j+1]) */

    /* ---------------- vector body: 4 doubles per iteration ------- */
    movq    %r8, %r10
    subq    $4, %r10                /* r10 = m - 4 (may be negative) */
    js      3f                      /* fewer than 4 points: scalar only */

2:
    leaq    (\src,%r9,8), %r11      /* &src[j] == &src[(j+1)-1] */
    vmovupd (%r11), %ymm0           /*   src[i-1] */
    vaddpd  8(%r11), %ymm0, %ymm0   /* + src[i]   */
    vaddpd  16(%r11), %ymm0, %ymm0  /* + src[i+1] */
    vdivpd  %ymm2, %ymm0, %ymm0     /* / 3.0      */
    leaq    (\dst,%r9,8), %r11
    vmovupd %ymm0, 8(%r11)          /* dst[j+1 .. j+4] */

    addq    $4, %r9
    cmpq    %r10, %r9
    jle     2b                      /* continue while j <= m-4 */

3:
    /* ---------------- scalar tail -------------------------------- */
    cmpq    %r8, %r9
    jge     5f
4:
    leaq    (\src,%r9,8), %r11
    vmovsd  (%r11), %xmm0
    vaddsd  8(%r11), %xmm0, %xmm0
    vaddsd  16(%r11), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    leaq    (\dst,%r9,8), %r11
    vmovsd  %xmm0, 8(%r11)

    incq    %r9
    cmpq    %r8, %r9
    jl      4b
5:
.endm

jacobi1d:
    .cfi_startproc

    testq   %rdi, %rdi
    jle     .Ldone                  /* tsteps <= 0 : nothing to do */

    movq    %rsi, %r8
    subq    $2, %r8                 /* m = n - 2 interior points */
    jle     .Ldone                  /* n < 3 : nothing to do */

    movq    %rdi, %rax              /* rax = remaining time steps */
    movq    %rdx, %rsi              /* rsi = A */
    movq    %rcx, %rdx              /* rdx = B */

    vbroadcastsd .LC3(%rip), %ymm2  /* ymm2 = {3.0,3.0,3.0,3.0} */

.Ltime:
    SWEEP   %rsi, %rdx              /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
    SWEEP   %rdx, %rsi              /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */

    decq    %rax
    jnz     .Ltime

    vzeroupper

.Ldone:
    ret
    .cfi_endproc
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align  8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
