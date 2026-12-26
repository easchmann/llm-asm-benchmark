# nrm2: returns sqrt(sum_{i=0}^{n-1} x[i]*x[i])
# System V AMD64 ABI:
#   rdi = n (long)
#   rsi = const double *x
#   return value in xmm0

    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    xorpd   %xmm0, %xmm0            # s = 0.0
    xorl    %ecx, %ecx              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # if n <= 0, s stays 0.0

.Lloop:
    movsd   (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    mulsd   %xmm1, %xmm1            # xmm1 = x[i]*x[i]
    addsd   %xmm1, %xmm0            # s += x[i]*x[i]
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    sqrtsd  %xmm0, %xmm0            # xmm0 = sqrt(s)
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
