/* jacobi1d: PolyBench-style 1-D Jacobi stencil
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * call-id: 722196
 */

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/* -------------------------------------------------------------------------
 * SWEEP src, dst
 *   for k = 0 .. m-1 :  dst[k+1] = (src[k] + src[k+1] + src[k+2]) / 3
 *   where  m = n-2  (held in %r8) and  %r10 = m & ~3  (vectorised extent).
 *   Uses %r9 as the induction variable, %ymm0 as accumulator,
 *   %ymm15 = { 3.0, 3.0, 3.0, 3.0 }.
 *   The summation order matches (a+b)+c of the scalar reference code.
 * ------------------------------------------------------------------------- */
    .macro SWEEP src, dst
    xorq    %r9, %r9                        /* k = 0 */

    cmpq    %r10, %r9
    jge     2f
1:                                          /* 4 doubles per iteration */
    vmovupd  (\src,%r9,8), %ymm0            /* src[k+0 .. k+3]   */
    vaddpd  8(\src,%r9,8), %ymm0, %ymm0     /* + src[k+1 .. k+4] */
    vaddpd 16(\src,%r9,8), %ymm0, %ymm0     /* + src[k+2 .. k+5] */
    vdivpd  %ymm15, %ymm0, %ymm0            /* / 3.0             */
    vmovupd %ymm0, 8(\dst,%r9,8)            /* dst[k+1 .. k+4]   */
    addq    $4, %r9
    cmpq    %r10, %r9
    jl      1b

2:                                          /* scalar remainder */
    cmpq    %r8, %r9
    jge     3f
    vmovsd   (\src,%r9,8), %xmm0
    vaddsd  8(\src,%r9,8), %xmm0, %xmm0
    vaddsd 16(\src,%r9,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(\dst,%r9,8)
    incq    %r9
    cmpq    %r8, %r9
    jl      2b
3:
    .endm


jacobi1d:
    .cfi_startproc
    testq   %rdi, %rdi                      /* tsteps <= 0 ? */
    jle     .Ldone

    movq    %rsi, %r8
    subq    $2, %r8                         /* m = n - 2 (interior count) */
    jle     .Ldone                          /* nothing interior to update */

    movq    %r8, %r10
    andq    $-4, %r10                        /* m rounded down to multiple of 4 */

    vbroadcastsd .LC3(%rip), %ymm15          /* 3.0 in all lanes */

.Ltloop:
    SWEEP   %rdx, %rcx                       /* B[i] <- avg of A neighbourhood */
    SWEEP   %rcx, %rdx                       /* A[i] <- avg of B neighbourhood */
    decq    %rdi
    jnz     .Ltloop

.Ldone:
    vzeroupper
    ret
    .cfi_endproc
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
