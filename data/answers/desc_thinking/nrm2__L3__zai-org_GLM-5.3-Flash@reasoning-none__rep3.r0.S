/*
 * double nrm2(long n, const double *x);
 *
 * Returns sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * System V AMD64:   n -> rdi,  x -> rsi,  result -> xmm0.
 * SSE2 only (x86-64 baseline). No external calls. Works for any n >= 1.
 */
        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* four 2-lane accumulators (xmm0..xmm3) */
        pxor    %xmm0, %xmm0
        pxor    %xmm1, %xmm1
        pxor    %xmm2, %xmm2
        pxor    %xmm3, %xmm3

        movq    %rdi, %rdx
        andq    $1, %rdx                /* rdx = n & 1  (odd-tail flag) */
        movq    %rdi, %rax
        shrq    $1, %rax                /* rax = n / 2  (number of pairs) */

        /* ---- main loop: 4 pairs (8 doubles) per iteration ---- */
        .p2align 4
.Lmain_loop:
        cmpq    $4, %rax
        jb      .Lrem
        movupd  0(%rsi),  %xmm4
        movupd  16(%rsi), %xmm5
        movupd  32(%rsi), %xmm6
        movupd  48(%rsi), %xmm7
        mulpd   %xmm4, %xmm4
        mulpd   %xmm5, %xmm5
        mulpd   %xmm6, %xmm6
        mulpd   %xmm7, %xmm7
        addpd   %xmm4, %xmm0
        addpd   %xmm5, %xmm1
        addpd   %xmm6, %xmm2
        addpd   %xmm7, %xmm3
        addq    $64, %rsi
        subq    $4, %rax
        jne     .Lmain_loop

        /* ---- leftover 0..3 pairs ---- */
.Lrem:
        testq   %rax, %rax
        je      .Ltail
        .p2align 4
.Lrem_loop:
        movupd  (%rsi), %xmm4
        mulpd   %xmm4, %xmm4
        addpd   %xmm4, %xmm0
        addq    $16, %rsi
        decq    %rax
        jne     .Lrem_loop

        /* ---- possible odd element ---- */
.Ltail:
        testq   %rdx, %rdx
        je      .Lreduce
        movsd   (%rsi), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm0

        /* ---- horizontal lane reduction + sqrt ---- */
.Lreduce:
        addpd   %xmm1, %xmm0
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm0
        movhlps %xmm0, %xmm4            /* xmm4 = high lane of xmm0 */
        addsd   %xmm4, %xmm0            /* sum of both lanes */
        sqrtsd  %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
