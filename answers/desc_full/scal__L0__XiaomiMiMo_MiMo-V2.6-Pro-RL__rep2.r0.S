/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *     n   -> %rdi        (long,  64-bit)
 *     a   -> %xmm0       (double)
 *     x   -> %rdx        (double *)
 *
 * Semantics:
 *     for (long i = 0; i < n; i++) x[i] = a * x[i];
 * x is updated in place; n >= 1 (n <= 0 is also handled safely).
 *
 * Implementation notes:
 *   - Only SSE2 is used, which is mandatory for x86-64, so the code runs
 *     on every AMD64 CPU (no AVX/AVX-512 required).
 *   - Main loop processes 8 doubles (64 bytes) per iteration with 4
 *     unaligned 128-bit loads/stores and 4 packed multiplies; the tail is
 *     handled with a 2-wide packed loop and, if needed, one scalar step.
 *   - All memory accesses use the unaligned forms (movupd), so x may have
 *     any alignment.
 *   - Speedup over scalar: 2x vector throughput on the heavy path.
 */

    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    /* nothing to do for n <= 0                                   */
    testq   %rdi, %rdi
    jle     .Ldone

    /* keep a scalar copy of a in %xmm5, broadcast a into %xmm0   */
    movapd  %xmm0, %xmm5          /* xmm5 = {a, 0}  (scalar a)   */
    unpcklpd %xmm0, %xmm0         /* xmm0 = {a, a}               */

    movq    %rdi, %rcx
    andq    $7, %rcx              /* rcx = n & 7 : tail count    */

    movq    %rdi, %rax
    shrq    $3, %rax              /* rax = n / 8 : 8-wide blocks */
    je      .Ldo2                 /* n < 8 -> go straight to tail*/

    .p2align 4
.Lloop8:
    movupd  (%rdx), %xmm1
    movupd  16(%rdx), %xmm2
    movupd  32(%rdx), %xmm3
    movupd  48(%rdx), %xmm4

    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4

    movupd  %xmm1, (%rdx)
    movupd  %xmm2, 16(%rdx)
    movupd  %xmm3, 32(%rdx)
    movupd  %xmm4, 48(%rdx)

    addq    $64, %rdx             /* advance by 8 elements       */
    decq    %rax
    jnz     .Lloop8

.Ldo2:
    movq    %rcx, %rax
    shrq    $1, %rax              /* number of remaining pairs   */
    je      .Ldo1

    .p2align 4
.Lloop2:
    movupd  (%rdx), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rdx)
    addq    $16, %rdx             /* advance by 2 elements       */
    decq    %rax
    jnz     .Lloop2

.Ldo1:
    andq    $1, %rcx              /* at most one element left    */
    je      .Ldone
    movsd   (%rdx), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, (%rdx)

.Ldone:
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
