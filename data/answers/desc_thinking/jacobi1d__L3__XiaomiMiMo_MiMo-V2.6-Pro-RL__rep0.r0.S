/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For each of the tsteps sweeps:
 *      for (i = 1; i < n-1; i++)
 *          B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *      for (i = 1; i < n-1; i++)
 *          A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *
 * A[0], A[n-1], B[0], B[n-1] are never written.
 *
 * Registers used (all caller-saved, no prologue/epilogue needed):
 *      rdi  remaining sweeps
 *      rsi  n
 *      rdx  A
 *      rcx  B
 *      r10  source interior pointer
 *      r11  destination interior pointer
 *      r8   number of 4-wide vector groups
 *      r9   scalar tail count (0..3)
 *      ymm3  = {3.0, 3.0, 3.0, 3.0}   (xmm3 low lane = 3.0)
 *
 * Innermost expressions are evaluated exactly like the C statement
 * (a + b) + c, then / 3.0 - vector lanes round identically.
 */

/* Expand one half-step: src interior in r10, dst interior in r11.
   Carries out  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
   for i = 1 .. n-2.  \ at-sign makes the labels unique. */
        .macro HALF_STEP
        leaq    -2(%rsi), %rax          /* m = n - 2 interior elements      */
        movq    %rax, %r8
        shrq    $2, %r8                 /* m / 4 vector groups              */
        andq    $3, %rax                /* m % 4 remaining elements         */
        movq    %rax, %r9

        testq   %r8, %r8
        je      .Lvecdone\@

.Lvec\@:
        vmovupd -8(%r10), %ymm0         /* src[i-1 .. i+2]                  */
        vaddpd   0(%r10), %ymm0, %ymm0  /* + src[i .. i+3]                  */
        vaddpd   8(%r10), %ymm0, %ymm0  /* + src[i+1 .. i+4]                */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                            */
        vmovupd %ymm0, 0(%r11)          /* dst[i .. i+3]                    */
        addq    $32, %r10
        addq    $32, %r11
        decq    %r8
        jne     .Lvec\@

.Lvecdone\@:
        testq   %r9, %r9
        je      .Lscdone\@

.Lsc\@:
        vmovsd  -8(%r10), %xmm0
        vaddsd   0(%r10), %xmm0, %xmm0
        vaddsd   8(%r10), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jne     .Lsc\@

.Lscdone\@:
        .endm

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        testq   %rdi, %rdi
        jle     .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        vbroadcastsd .LC0(%rip), %ymm3  /* 3.0 in every lane                */

.Lsweep:
        /* ---- half step 1: B interior <- average of A neighbours ---- */
        leaq    8(%rdx), %r10           /* &A[1] : source interior          */
        leaq    8(%rcx), %r11           /* &B[1] : destination interior     */
        HALF_STEP

        /* ---- half step 2: A interior <- average of B neighbours ---- */
        leaq    8(%rcx), %r10           /* &B[1] : source interior          */
        leaq    8(%rdx), %r11           /* &A[1] : destination interior     */
        HALF_STEP

        decq    %rdi
        jne     .Lsweep

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.LC0:
        .double 3.0
