/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 Linux, System V ABI, AT&T syntax, GNU assembler.
 *
 * Register convention inside the function (all caller-saved, so nothing
 * needs to be preserved on the stack):
 *   rdi = tsteps counter
 *   rdx = A (base, never modified)
 *   rcx = B (base, never modified)
 *   r10 = (n-2) / 4   -> number of 256-bit chunks in one sweep
 *   r11 = (n-2) % 4   -> number of scalar tail elements in one sweep
 *   ymm3 = (3.0,3.0,3.0,3.0)     xmm4 = 3.0
 *   rsi, r8, r9, xmm/ymm temps are free scratch.
 */

        .text

/* --------------------------------------------------------------------
 * SWEEP:  for (i = 1; i < n-1; i++)
 *            dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
 *
 * %1 = source base register, %2 = destination base register
 *      (both left unchanged)
 * The inner loop computes 4 elements (one AVX2 register) per iteration;
 * a scalar loop finishes the remaining 0..3 elements.
 * Only indices 1 .. n-2 are written, indices 0 and n-1 are untouched.
 * All loads stay inside [src+0 .. src+n-1].
 * ------------------------------------------------------------------ */
        .macro  SWEEP SRC, DST
        leaq    8(\SRC), %r9            /* r9 = &src[1]  (current i)  */
        leaq    8(\DST), %r8            /* r8 = &dst[1]               */

        movq    %r10, %rsi              /* vector chunk counter       */
        testq   %rsi, %rsi
        je      .Lvswe\@

        .p2align 4
.Lvloop\@:
        vmovupd -8(%r9), %ymm0          /* src[i-1 .. i+2]            */
        vmovupd   (%r9), %ymm1          /* src[i   .. i+3]            */
        vmovupd  8(%r9), %ymm2          /* src[i+1 .. i+4]            */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (src[i-1] + src[i])        */
        vaddpd  %ymm2, %ymm0, %ymm0     /*                 + src[i+1] */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                      */
        vmovupd %ymm0, (%r8)            /* dst[i .. i+3]              */
        addq    $32, %r9
        addq    $32, %r8
        decq    %rsi
        jne     .Lvloop\@
.Lvswe\@:

        movq    %r11, %rsi              /* scalar tail counter        */
        testq   %rsi, %rsi
        je      .Lsdone\@
.Lsloop\@:
        vmovsd  -8(%r9), %xmm0
        vaddsd    (%r9), %xmm0, %xmm0
        vaddsd   8(%r9), %xmm0, %xmm0
        vdivsd   %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r9
        addq    $8, %r8
        decq    %rsi
        jne     .Lsloop\@
.Lsdone\@:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B                     */
        leaq    -2(%rsi), %r11          /* count = n-2                */
        movq    %r11, %r10
        shrq    $2, %r10                /* chunks = count / 4         */
        andq    $3, %r11                /* tail   = count % 4         */

        vbroadcastsd .Lthree(%rip), %ymm3
        vmovsd       .Lthree(%rip), %xmm4

        testq   %rdi, %rdi
        je      .Ldone

        .p2align 4
.Ltloop:
        SWEEP   %rdx, %rcx              /* B[i] = f(A) : src=A, dst=B */
        SWEEP   %rcx, %rdx              /* A[i] = f(B) : src=B, dst=A */
        decq    %rdi
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  32
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0
