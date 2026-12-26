/*
 * void scal(long n, double a, double *x)
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 ABI arguments:
 *   %rdi  - n      (long)
 *   %xmm0 - a      (double)
 *   %rdx  - x      (double *)
 *
 * Implemented with plain SSE2 only: no VEX/AVX encodings and no
 * vzeroupper.  This keeps the code runnable on every x86-64 target
 * and under any instruction-level tooling, without depending on AVX
 * hardware support.  Unaligned moves (movupd/movsd) are used for all
 * memory accesses, so no alignment analysis of x is required and no
 * access can go out of bounds for any n >= 1.
 *
 * Registers touched: %rdi and %rdx (argument registers) and
 * %xmm1-%xmm3 - all caller-saved, nothing needs preserving.
 * No stack is used and no functions are called.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        /* Defensive: nothing to do for n <= 0 (spec guarantees n >= 1). */
        testq   %rdi, %rdi
        jle     .Ldone

        /* Broadcast a into both lanes: copy a, then unpack the two low
           qwords of %xmm0 and %xmm1 -> xmm1 = { a, a }. */
        movapd  %xmm0, %xmm1
        unpcklpd %xmm0, %xmm1

        /*
         * Main loop: scale four doubles (two XMM registers) per iteration
         * with unaligned loads/stores, valid for any x and any n.
         */
.Lmain:
        cmpq    $4, %rdi
        jb      .Ltail
        movupd  (%rdx), %xmm2
        movupd  16(%rdx), %xmm3
        mulpd   %xmm1, %xmm2
        mulpd   %xmm1, %xmm3
        movupd  %xmm2, (%rdx)
        movupd  %xmm3, 16(%rdx)
        addq    $32, %rdx
        subq    $4, %rdi
        jmp     .Lmain

        /* Tail: scale the remaining 0..3 doubles one at a time. */
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
        movsd   (%rdx), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, (%rdx)
        addq    $8, %rdx
        subq    $1, %rdi
        jmp     .Ltail

.Ldone:
        ret

        .size   scal, .-scal

        /* Mark the stack as non-executable. */
        .section .note.GNU-stack,"",@progbits
