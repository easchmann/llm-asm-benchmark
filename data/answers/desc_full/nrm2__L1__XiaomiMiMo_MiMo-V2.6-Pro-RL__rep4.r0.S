        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        # System V AMD64 ABI:
        #   rdi = n   (n >= 1)
        #   rsi = x   (const double *, n elements)
        #   result returned in xmm0

        xorpd   %xmm1, %xmm1              # s = 0.0
        leaq    (%rsi,%rdi,8), %rdx       # end = &x[n]

.Lloop:
        movsd   (%rsi), %xmm0             # xmm0 = x[i]
        mulsd   %xmm0, %xmm0              # xmm0 = x[i] * x[i]
        addsd   %xmm0, %xmm1              # s    = s + x[i]*x[i]
        addq    $8, %rsi                  # i++
        cmpq    %rdx, %rsi
        jb      .Lloop                    # while (p != end)

        sqrtsd  %xmm1, %xmm0              # return sqrt(s)
        ret
        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
