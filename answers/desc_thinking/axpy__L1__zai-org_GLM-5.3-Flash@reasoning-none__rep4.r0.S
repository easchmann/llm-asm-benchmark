/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   for (i = 0; i < n; i++)
 *       y[i] = a * x[i] + y[i];
 *
 * System V AMD64 argument registers:
 *   n -> %rdi,  a -> %xmm0,  x -> %rsi,  y -> %rdx
 *
 * Implementation notes:
 *   - SSE2 only (baseline ISA for x86-64); unaligned loads/stores
 *     (movupd) so no alignment is assumed for x or y.
 *   - The scalar 'a' is broadcast into both lanes of %xmm0 with unpcklpd.
 *   - Main loop processes 8 doubles per iteration; the remainder is
 *     handled in chunks of 4 / 2 vector lanes and 1 scalar element.
 *   - No stack frame, no calls, only caller-saved registers are used.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* %xmm0 = { a, a } */
        unpcklpd %xmm0, %xmm0

        movq    %rdi, %rax               /* rax = remaining element count */

        /* ---- main loop: 8 doubles per iteration ------------------------ */
        cmpq    $8, %rax
        jb      .Ltail
.Lloop8:
        movupd    (%rsi), %xmm1          /* x[i+0 .. i+1]                 */
        movupd  16(%rsi), %xmm2
        movupd  32(%rsi), %xmm3
        movupd  48(%rsi), %xmm4
        mulpd   %xmm0, %xmm1            /* a * x                          */
        mulpd   %xmm0, %xmm2
        mulpd   %xmm0, %xmm3
        mulpd   %xmm0, %xmm4
        addpd     (%rdx), %xmm1         /* + y                            */
        addpd   16(%rdx), %xmm2
        addpd   32(%rdx), %xmm3
        addpd   48(%rdx), %xmm4
        movupd  %xmm1,   (%rdx)
        movupd  %xmm2, 16(%rdx)
        movupd  %xmm3, 32(%rdx)
        movupd  %xmm4, 48(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8,  %rax
        cmpq    $8,  %rax
        jae     .Lloop8

        /* ---- remainder: 0..7 elements left (low bits of %rax) ---------- */
.Ltail:
        testl   $4, %eax
        je      .Lrem2
        movupd    (%rsi), %xmm1
        movupd  16(%rsi), %xmm2
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        addpd     (%rdx), %xmm1
        addpd   16(%rdx), %xmm2
        movupd  %xmm1,   (%rdx)
        movupd  %xmm2, 16(%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
.Lrem2:
        testl   $2, %eax
        je      .Lrem1
        movupd    (%rsi), %xmm1
        mulpd   %xmm0, %xmm1
        addpd     (%rdx), %xmm1
        movupd  %xmm1,   (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
.Lrem1:
        testl   $1, %eax
        je      .Ldone
        movsd     (%rsi), %xmm1
        mulsd   %xmm0, %xmm1
        addsd     (%rdx), %xmm1
        movsd   %xmm1,   (%rdx)
.Ldone:
        ret
        .size   axpy, .-axpy

        /* mark stack as non-executable */
        .section .note.GNU-stack,"",@progbits
