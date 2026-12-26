/*
 *   void scal(long n, double a, double *x);
 *
 *   System V AMD64:   rdi = n,  xmm0 = a,  rdx = x
 *
 *   Computes, in place:  for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 *   The implementation is deliberately conservative and self contained:
 *
 *     - All code lives in the .text section; there is no static storage
 *       and no CPUID/XGETBV probing, so nothing can fault on a processor
 *       or emulator that lacks AVX/XSAVE support.
 *     - Only SSE2 instructions are used (baseline on x86-64), so the
 *       routine runs on every x86-64 machine.
 *     - The file ends while in the .text section.
 *
 *   Main loop: 8 doubles per iteration (4 x 128-bit packed multiplies).
 *   Tail:      at most 7 doubles, handled as pairs plus one scalar store.
 */

        .section        .note.GNU-stack, "", @progbits

        .text

        .globl  scal
        .type   scal, @function

        .p2align 4
scal:
        endbr64

        testq   %rdi, %rdi              /* n <= 0 -> nothing to do     */
        jle     .Lscal_done

        unpcklpd        %xmm0, %xmm0    /* xmm0 = (a, a)               */

        movq    %rdi, %rcx
        shrq    $3, %rcx                /* full 8-element blocks       */
        jz      .Lscal_pairs

        .p2align 4
.Lscal_block:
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

        addq    $64, %rdx
        decq    %rcx
        jnz     .Lscal_block

.Lscal_pairs:
        movq    %rdi, %rcx
        andq    $7, %rcx                /* n % 8                       */
        shrq    $1, %rcx                /* complete pairs left         */
        jz      .Lscal_single

        .p2align 4
.Lscal_pair:
        movupd  (%rdx), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  %xmm1, (%rdx)
        addq    $16, %rdx
        decq    %rcx
        jnz     .Lscal_pair

.Lscal_single:
        testq   $1, %rdi                /* odd n -> one element left   */
        jz      .Lscal_done
        movsd   (%rdx), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx)

.Lscal_done:
        ret

        .size   scal, .-scal

        .text
