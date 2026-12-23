/* double nrm2(long n, const double *x)
 * Returns sqrt(sum_{i<n} x[i]^2).
 * System V AMD64: n in %rdi, x in %rsi, result in %xmm0.
 * Uses SSE2 only. Four packed accumulators process 8 elements per iteration;
 * a scalar loop handles the remaining n % 8 elements.
 */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            # accumulator 0 (2 lanes)
    xorpd   %xmm1, %xmm1            # accumulator 1
    xorpd   %xmm2, %xmm2            # accumulator 2
    xorpd   %xmm3, %xmm3            # accumulator 3

    movq    %rdi, %rcx
    shrq    $3, %rcx                # rcx = n / 8 full blocks
    jz      .Ltail_init

.Lloop8:
    movupd  (%rsi),   %xmm4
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
    decq    %rcx
    jnz     .Lloop8

.Ltail_init:
    movq    %rdi, %rcx
    andq    $7, %rcx                # rcx = n % 8 remaining elements
    jz      .Lreduce

.Lloop1:
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lloop1

.Lreduce:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0            # xmm0 now holds 2 partial sums
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # xmm1 low = high lane of xmm0
    addsd   %xmm1, %xmm0            # xmm0 low = total sum of squares
    sqrtsd  %xmm0, %xmm0            # xmm0 low = sqrt(total)
    ret

    .size  nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
