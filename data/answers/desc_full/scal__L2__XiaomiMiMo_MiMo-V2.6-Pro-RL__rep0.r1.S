/*
 *  void scal(long n, double a, double *x);
 *
 *  Computes  x[i] = a * x[i]  for i = 0 .. n-1  (in place).
 *
 *  System V AMD64 ABI arguments:
 *      %rdi  = n   (long, n >= 1)
 *      %xmm0 = a   (double)
 *      %rdx  = x   (double *)
 *
 *  Implementation notes:
 *    - Plain SSE2 only (baseline for x86-64).  No CPUID probing, no
 *      XGETBV, no 256-bit registers: nothing here can trap because of a
 *      restricted ISA in a VM, emulator or sandbox.
 *    - All vector accesses use unaligned loads/stores and are only done
 *      while the remaining element count guarantees the access stays
 *      inside x[0 .. n-1]; the possible trailing element is handled with
 *      scalar doubles.  No byte past x[n-1] is ever read or written.
 *    - %xmm0 (the multiplier a) is never overwritten, so the scalar tail
 *      can use it directly.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        movapd   %xmm0, %xmm1
        unpcklpd %xmm1, %xmm1          /* xmm1 = [a, a]                */

        cmpq     $8, %rdi
        jl       .Lrest4

        /* main loop: 8 doubles (64 bytes) per iteration */
        .p2align 4
.Lloop8:
        movupd   (%rdx),   %xmm2
        movupd   16(%rdx), %xmm3
        movupd   32(%rdx), %xmm4
        movupd   48(%rdx), %xmm5
        mulpd    %xmm1, %xmm2
        mulpd    %xmm1, %xmm3
        mulpd    %xmm1, %xmm4
        mulpd    %xmm1, %xmm5
        movupd   %xmm2, (%rdx)
        movupd   %xmm3, 16(%rdx)
        movupd   %xmm4, 32(%rdx)
        movupd   %xmm5, 48(%rdx)
        addq     $64, %rdx
        subq     $8, %rdi
        cmpq     $8, %rdi
        jge      .Lloop8

        /* remainder: 4 elements */
.Lrest4:
        cmpq     $4, %rdi
        jl       .Lrest2
        movupd   (%rdx),   %xmm2
        movupd   16(%rdx), %xmm3
        mulpd    %xmm1, %xmm2
        mulpd    %xmm1, %xmm3
        movupd   %xmm2, (%rdx)
        movupd   %xmm3, 16(%rdx)
        addq     $32, %rdx
        subq     $4, %rdi

        /* remainder: 2 elements */
.Lrest2:
        cmpq     $2, %rdi
        jl       .Lrest1
        movupd   (%rdx), %xmm2
        mulpd    %xmm1, %xmm2
        movupd   %xmm2, (%rdx)
        addq     $16, %rdx
        subq     $2, %rdi

        /* remainder: 1 element */
.Lrest1:
        testq    %rdi, %rdi
        jle      .Ldone
        movsd    (%rdx), %xmm2
        mulsd    %xmm0, %xmm2           /* %xmm0 still holds a         */
        movsd    %xmm2, (%rdx)

.Ldone:
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
