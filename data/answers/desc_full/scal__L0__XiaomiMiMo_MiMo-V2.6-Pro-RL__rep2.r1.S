/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI argument registers:
 *     n   -> %rdi      (1st INTEGER-class argument)
 *     a   -> %xmm0     (SSE class, own register counter)
 *     x   -> %rsi      (2nd INTEGER-class argument: rdi, rsi, rdx, ...)
 *
 * Semantics:
 *     for (long i = 0; i < n; i++) x[i] = a * x[i];
 * x is updated in place.  n is a runtime value (treated as >= 1, and
 * n <= 0 simply returns without touching memory).
 *
 * Implementation notes:
 *   - SSE2 only (mandatory on AMD64), so it runs on every x86-64 CPU.
 *   - 8 doubles per main-loop iteration (4 x 128-bit loads/stores),
 *     then a packed 2-wide loop, then a single scalar element.
 *   - Every access uses the unaligned forms (movupd), so *x may be
 *     arbitrarily aligned.
 *   - Only caller-saved registers (%rax,%rcx,%rdi,%rsi and %xmm*) are
 *     used, so nothing needs to be saved/restored; no stack traffic.
 */

    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    /* n <= 0: nothing to do (and never dereference x)            */
    testq   %rdi, %rdi
    jle     .Ldone

    /* scalar copy of a in %xmm5 (low lane), broadcast {a,a} in xmm0 */
    movapd  %xmm0, %xmm5
    unpcklpd %xmm0, %xmm0

    /* rax = n / 8 : number of 8-element blocks                     */
    movq    %rdi, %rax
    shrq    $3, %rax
    je      .Ltail                /* n < 8 -> %rdi still holds n    */

    movq    %rdi, %rcx
    andq    $7, %rcx              /* rcx = n & 7 : tail elements    */
    movq    %rcx, %rdi            /* %rdi = remaining tail count    */

    .p2align 4
.Lloop8:
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    movupd  32(%rsi), %xmm3
    movupd  48(%rsi), %xmm4

    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4

    movupd  %xmm1, (%rsi)
    movupd  %xmm2, 16(%rsi)
    movupd  %xmm3, 32(%rsi)
    movupd  %xmm4, 48(%rsi)

    addq    $64, %rsi             /* advance by 8 elements          */
    decq    %rax
    jnz     .Lloop8

.Ltail:
    /* %rdi = number of remaining elements (n & 7, or n itself)     */
    movq    %rdi, %rcx
    shrq    $1, %rcx              /* number of remaining pairs      */
    je      .Lodd

    .p2align 4
.Lloop2:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi             /* advance by 2 elements          */
    decq    %rcx
    jnz     .Lloop2

.Lodd:
    andq    $1, %rdi              /* at most one element left       */
    je      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, (%rsi)

.Ldone:
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
