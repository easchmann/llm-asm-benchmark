/*
 * jacobi1d — x86-64 Assembly (GNU as, AT&T syntax, System V AMD64 ABI)
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Arguments:
 *   %rdi = tsteps,  %rsi = n,  %rdx = A,  %rcx = B
 *
 * Semantics (kept exactly as in the C reference):
 *   for t in 1..tsteps:
 *       B[1..n-2] written from A[0..n-1]   (A is untouched during this sweep)
 *       A[1..n-2] written from B[0..n-1]   (B is complete before it is read)
 *
 * Strategy: 256-bit AVX2 vectors of 4 doubles for the main loop, scalar SSE2
 * tail for the last (n-2) % 4 elements.  The result is bit-for-bit identical
 * to the C code: each element is computed as ((x0+x1)+x2)/3.0 in doubles,
 * with the division performed by a true `divpd`, not a reciprocal multiply.
 *
 * Register usage (caller-saved only, so no callee-saved register is touched
 * and no stack frame / prologue save is needed):
 *   %rdi  = tsteps counter (decremented once per time step)
 *   %rdx  = &A[1]  (fixed),  %rcx = &B[1]  (fixed)
 *   %r8   = vcount = (n-2) >> 2
 *   %r9   = tail   = (n-2) & 3
 *   %rax  = running source pointer,  %r10 = running destination pointer
 *   %r11  = vector loop counter,     %rsi = scalar loop counter
 *   %ymm3 = broadcast {3.0,3.0,3.0,3.0}   (xmm3 = scalar 3.0 for the tail)
 */

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* ---- early outs (outside the stated preconditions, handled safely) ---- */
    testq   %rdi, %rdi
    jle     .Ldone                  /* tsteps <= 0 -> nothing to do          */
    leaq    -2(%rsi), %r8           /* m = n - 2                             */
    testq   %r8, %r8
    jle     .Ldone                  /* n <= 2 -> nothing to do               */

    /* ---- prologue precomputation ---- */
    movq    %r8, %r9
    andq    $3, %r9                 /* tail   = m & 3                        */
    shrq    $2, %r8                 /* vcount = m >> 2                       */
    leaq    8(%rdx), %rdx           /* &A[1]                                 */
    leaq    8(%rcx), %rcx           /* &B[1]                                 */
    vbroadcastsd .LC0(%rip), %ymm3  /* {3.0,3.0,3.0,3.0}                     */

/***********************************************************************
 *  Time-step loop:  sweeps A->B then B->A, exactly tsteps times.
 ***********************************************************************/
    .p2align 4
.Ltloop:

/* ---------------------------------------------------------------------
 *  Sweep 1:  source = A (%rdx),  destination = B (%rcx)
 * --------------------------------------------------------------------- */
    movq    %rdx, %rax              /* p = &A[1]                             */
    movq    %rcx, %r10              /* q = &B[1]                             */
    movq    %r8, %r11
    testq   %r11, %r11
    jz      .Ltail1

    .p2align 4
.Lv1:   /* k-th vector: writes i = 4k+1 .. 4k+4 */
    vmovupd -8(%rax), %ymm0         /* src[4k   .. 4k+3] : left  neighbours  */
    vmovupd  0(%rax), %ymm1         /* src[4k+1 .. 4k+4] : centre elements   */
    vmovupd  8(%rax), %ymm2         /* src[4k+2 .. 4k+5] : right neighbours  */
    vaddpd  %ymm1, %ymm0, %ymm0     /* (left + centre)                       */
    vaddpd  %ymm2, %ymm0, %ymm0     /* + right                               */
    vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                                 */
    vmovupd %ymm0, 0(%r10)          /* dst[4k+1 .. 4k+4]                     */
    addq    $32, %rax
    addq    $32, %r10
    decq    %r11
    jnz     .Lv1

.Ltail1:
    movq    %r9, %rsi
    testq   %rsi, %rsi
    jz      .Lsweep2
.Ls1:   /* scalar remainder: i = 4*vcount+1 .. n-2 */
    vmovsd  -8(%rax), %xmm0         /* src[i-1]                              */
    vmovsd   0(%rax), %xmm1         /* src[i]                                */
    vmovsd   8(%rax), %xmm2         /* src[i+1]                              */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0     /* xmm3 = scalar 3.0                     */
    vmovsd  %xmm0, 0(%r10)          /* dst[i]                                */
    addq    $8, %rax
    addq    $8, %r10
    decq    %rsi
    jnz     .Ls1

/* ---------------------------------------------------------------------
 *  Sweep 2:  source = B (%rcx),  destination = A (%rdx)
 * ---------------------------------------------------------------------
 *  (B is now completely up to date, exactly as in the C reference.)
 * --------------------------------------------------------------------- */
.Lsweep2:
    movq    %rcx, %rax              /* p = &B[1]                             */
    movq    %rdx, %r10              /* q = &A[1]                             */
    movq    %r8, %r11
    testq   %r11, %r11
    jz      .Ltail2

    .p2align 4
.Lv2:
    vmovupd -8(%rax), %ymm0
    vmovupd  0(%rax), %ymm1
    vmovupd  8(%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r10)
    addq    $32, %rax
    addq    $32, %r10
    decq    %r11
    jnz     .Lv2

.Ltail2:
    movq    %r9, %rsi
    testq   %rsi, %rsi
    jz      .Lnextstep
.Ls2:
    vmovsd  -8(%rax), %xmm0
    vmovsd   0(%rax), %xmm1
    vmovsd   8(%rax), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r10)
    addq    $8, %rax
    addq    $8, %r10
    decq    %rsi
    jnz     .Ls2

/* --------------------------------------------------------------------- */
.Lnextstep:
    decq    %rdi                    /* one time step done                    */
    jnz     .Ltloop

.Ldone:
    vzeroupper
    ret
    .size	jacobi1d, .-jacobi1d

/* ---------------------------------------------------------------------
 *  Constants
 * --------------------------------------------------------------------- */
    .section .rodata
    .align  8
.LC0:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
