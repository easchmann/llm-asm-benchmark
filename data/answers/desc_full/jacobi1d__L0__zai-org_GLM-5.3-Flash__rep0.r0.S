/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B) {
 *     for (long t = 0; t < tsteps; t++) {
 *         for (long i = 1; i < n - 1; i++)
 *             B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
 *         for (long i = 1; i < n - 1; i++)
 *             A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
 *     }
 * }
 *
 * GNU assembler (GAS), AT&T syntax, x86-64 System V ABI.
 * Uses AVX (128/256-bit) for the main loop and a scalar tail.
 *
 * Register usage:
 *   %rdi : tsteps (decremented each timestep)
 *   %rsi : n (preserved)
 *   %rdx : source pointer for inner loops (A or B)
 *   %rcx : destination pointer for inner loops (B or A)
 *   %r8  : n - 2  (last writable index)
 *   %r9  : n - 4  (exclusive upper bound for 4-wide vector loop)
 *   %r10 : loop index i
 *   %ymm3: broadcast 3.0
 *   %ymm0-2, %xmm0-2: temporaries
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/*
 * STENCIL src, dst
 *
 * for (i = 1; i <= n-2; i++)
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
 *
 * Vector loop: 4 doubles per iteration (loads src[i-1..i+2],
 * src[i..i+3], src[i+1..i+4] unaligned; all three adds per lane
 * are in the same left-to-right order as the scalar loop).
 * Scalar loop: handles the remaining 1-3 elements.
 */
.macro STENCIL src, dst
    mov     $1, %r10                /* i = 1 */
    cmp     %r9, %r10
    jge     91f                     /* skip vector loop if i >= n-4 */

.Lvec\@:
    vmovupd -8(\src,%r10,8), %ymm0  /* src[i-1 .. i+2] */
    vmovupd (\src,%r10,8),    %ymm1 /* src[i   .. i+3] */
    vmovupd 8(\src,%r10,8),   %ymm2 /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0     /* A[i-1] + A[i] */
    vaddpd  %ymm2, %ymm0, %ymm0     /* ... + A[i+1] */
    vdivpd  %ymm3, %ymm0, %ymm0     /* ... / 3.0 */
    vmovupd %ymm0, (\dst,%r10,8)
    add     $4, %r10
    cmp     %r9, %r10
    jl      .Lvec\@

91:
    cmp     %r8, %r10
    jg      92f                     /* done if i > n-2 */

.Lscl\@:
    vmovsd  -8(\src,%r10,8), %xmm0
    vmovsd  (\src,%r10,8),   %xmm1
    vmovsd  8(\src,%r10,8),  %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r10,8)
    inc     %r10
    cmp     %r8, %r10
    jle     .Lscl\@
92:
.endm

jacobi1d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    lea     -2(%rsi), %r8           /* r8 = n - 2 : last written index  */
    lea     -4(%rsi), %r9           /* r9 = n - 4 : vector loop bound   */
    vbroadcastsd .Lthree(%rip), %ymm3   /* ymm3 = {3.0, 3.0, 3.0, 3.0} */

.Ltloop:
    STENCIL %rdx, %rcx              /* B[i] = (A[i-1] + A[i] + A[i+1])/3 */
    STENCIL %rcx, %rdx              /* A[i] = (B[i-1] + B[i] + B[i+1])/3 */
    dec     %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
