    .section .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64: RDI = n, RSI = x, RDX = y, result in XMM0 low double.
 dot:
    # Zero the two accumulators (A in XMM0, B in XMM1).
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    # RAX = remaining element count; run the vector loop only while >= 8.
    movq    %rdi, %rax
    cmp     $8, %rax
    jb      .Ltail

.Lloop:
    # Pairs 0: x[i..i+1] * y[i..i+1] -> XMM0
    movupd  0(%rsi), %xmm2
    movupd  0(%rdx), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    # Pairs 1: x[i+2..i+3] * y[i+2..i+3] -> XMM1
    movupd  16(%rsi), %xmm4
    movupd  16(%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1

    # Pairs 2 -> XMM0
    movupd  32(%rsi), %xmm2
    movupd  32(%rdx), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    # Pairs 3 -> XMM1
    movupd  48(%rsi), %xmm4
    movupd  48(%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1

    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rax
    cmp     $8, %rax
    jae     .Lloop

.Ltail:
    # Horizontal fold of the two vector accumulators.
    # Note: if the main loop never ran, XMM0/XMM1 are both zero, so this
    # fold produces 0 and the tail loop alone computes the correct result.
    addpd   %xmm1, %xmm0        # lane0 = A0+B0, lane1 = A1+B1
    movhlps %xmm0, %xmm6        # XMM6 lane0 = upper lane of XMM0
    addsd   %xmm6, %xmm0        # XMM0 lane0 = total of all vector work

.Ltailloop:
    test    %rax, %rax
    jz      .Ldone
    movsd   (%rsi), %xmm7
    mulsd   (%rdx), %xmm7
    addsd   %xmm7, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Ltailloop

.Ldone:
    ret

    .size   dot, .-dot
