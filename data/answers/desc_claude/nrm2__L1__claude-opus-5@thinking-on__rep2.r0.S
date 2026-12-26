    .text
    .globl  nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
#   %rdi = n   (n >= 1)
#   %rsi = x
# returns sqrt(sum_{i=0}^{n-1} x[i]*x[i]) in %xmm0
#
# The accumulation is performed strictly in index order with one
# accumulator, so the result is bit-for-bit identical to the plain
# sequential C loop (no reassociation, no FMA contraction).

nrm2:
    xorpd   %xmm0, %xmm0            # s = 0.0

    movq    %rdi, %rcx
    shrq    $2, %rcx                # number of 4-element blocks
    andq    $3, %rdi                # leftover elements
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lblock:
    movsd   0(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    movsd   8(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

    movsd   16(%rsi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0

    movsd   24(%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0

    addq    $32, %rsi
    decq    %rcx
    jne     .Lblock

.Ltail:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lone:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jne     .Lone

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
