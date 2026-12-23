/* jacobi1d: 1-D Jacobi 3-point stencil
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   for (long t = 0; t < tsteps; t++) {
 *       for (long i = 1; i < n-1; i++)
 *           B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (long i = 1; i < n-1; i++)
 *           A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * Implementation notes:
 *  - Each time step is two full stencil passes (they cannot be fused:
 *    pass 2 reads B[i+1], which pass 1 must have finished producing).
 *  - Interior loop (i = 1 .. n-2) is split into a 4-wide AVX vector
 *    part and a 0..3-iteration scalar tail (VEX scalar forms, so there
 *    is no AVX/SSE transition inside).
 *  - Per-lane operation order ((left + center) + right) / 3.0 exactly
 *    matches the C expression, including rounding (real division by
 *    3.0, no reciprocal approximation).
 *  - Leaf function: no calls, no stack frame, and only caller-saved
 *    registers are used (rbx/rbp/r12-r15 are untouched), so nothing
 *    has to be saved or restored.  vzeroupper is executed before ret.
 *
 * Register use:
 *  rdi = tsteps (unchanged)     rsi = n (unchanged)
 *  rdx = A base (unchanged)     rcx = B base (unchanged)
 *  r8  = t                      r9  = i (element index)
 *  r10 = 1 + 4*((n-2)/4)  = vector-loop end / tail start   (invariant)
 *  r11 = n - 1            = exclusive upper bound of i     (invariant)
 *  ymm4 = 3.0 broadcast to all lanes (low lane used by scalar tail)
 */

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* One full stencil pass: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 * for i = 1 .. n-2.  Uses invariant r10 (vector end / tail start),
 * r11 (n-1) and ymm4 (3.0).  Clobbers r9, ymm0.  Macro expands inline,
 * so this code is emitted twice with no calls involved.
 */
.macro STENCIL src, dst
    movq    $1, %r9                         /* i = 1 */
    cmpq    %r10, %r9
    jge     .Lst_tail\@                     /* < 4 interior elems: skip */
.Lst_vec\@:                                 /* vector loop: 4 doubles/iter */
    vmovupd -8(\src,%r9,8), %ymm0           /* src[i-1 .. i+2] */
    vaddpd   0(\src,%r9,8), %ymm0, %ymm0    /* left + center */
    vaddpd   8(\src,%r9,8), %ymm0, %ymm0    /*     + right   */
    vdivpd  %ymm4, %ymm0, %ymm0             /*     / 3.0     */
    vmovupd %ymm0, 0(\dst,%r9,8)            /* dst[i .. i+3] */
    addq    $4, %r9
    cmpq    %r10, %r9
    jl      .Lst_vec\@
.Lst_tail\@:                                /* scalar tail: 0..3 iters */
    cmpq    %r11, %r9
    jge     .Lst_done\@
.Lst_scalar\@:
    vmovsd  -8(\src,%r9,8), %xmm0           /* src[i-1] */
    vaddsd   0(\src,%r9,8), %xmm0, %xmm0    /* left + center */
    vaddsd   8(\src,%r9,8), %xmm0, %xmm0    /*     + right   */
    vdivsd  %xmm4, %xmm0, %xmm0             /*     / 3.0     */
    vmovsd  %xmm0, 0(\dst,%r9,8)            /* dst[i] */
    addq    $1, %r9
    cmpq    %r11, %r9
    jl      .Lst_scalar\@
.Lst_done\@:
.endm

jacobi1d:
    /* --- loop-invariant setup (hoisted out of both loops) --- */
    movq    %rsi, %rax
    subq    $2, %rax                        /* m = n - 2 interior elems (>=1) */
    shrq    $2, %rax                        /* full 4-wide vectors = m / 4 */
    leaq    1(,%rax,4), %r10                /* r10 = 1 + 4*(m/4) */
    leaq    -1(%rsi), %r11                  /* r11 = n - 1 */
    vbroadcastsd .LC3(%rip), %ymm4          /* all lanes = 3.0 */

    xorl    %r8d, %r8d                      /* t = 0 */
    cmpq    %rdi, %r8
    jge     .Lret                           /* safety (tsteps >= 1 given) */

.Ltime:                                     /* outer loop over time steps */
    STENCIL %rdx, %rcx                      /* pass 1: B <- stencil(A) */
    STENCIL %rcx, %rdx                      /* pass 2: A <- stencil(B) */
    addq    $1, %r8                         /* t++ */
    cmpq    %rdi, %r8
    jl      .Ltime

.Lret:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
