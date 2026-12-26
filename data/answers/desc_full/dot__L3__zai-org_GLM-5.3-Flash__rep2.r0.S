# double dot(long n, const double *x, const double *y)
# XMM0 accumulator holds pairwise products of two doubles per iteration.
    .text
    .globl  dot
    .align  16
dot:
    # rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0        # zero the accumulator (two double lanes)

    movq    %rdi, %rax          # copy n
    shrq    $1, %rax            # number of 2-element chunks
    testq   %rax, %rax
    jz      .Ltail

.Lloop:
    movupd  (%rsi), %xmm1       # x[i], x[i+1]
    movupd  (%rdx), %xmm2       # y[i], y[i+1]
    mulpd   %xmm2, %xmm1        # x[i]*y[i], x[i+1]*y[i+1]
    addpd   %xmm1, %xmm0        # accumulate into xmm0
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rax
    jnz     .Lloop

.Ltail:
    testq   $1, %rdi            # odd n? handle the leftover element
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0

.Ldone:
    # horizontally add the two lanes of the accumulator:
    # xmm0 = [a, b]; after movhlps, xmm1 low = b (upper lane of xmm0)
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0        # xmm0 = a + b
    ret
