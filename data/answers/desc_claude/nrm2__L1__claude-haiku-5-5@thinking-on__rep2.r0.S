# nrm2.S - Euclidean norm of a double vector, x86-64 Linux, System V ABI
#   double nrm2(long n, const double *x);
#   rdi = n, rsi = x, result in xmm0

        .text
        .globl  nrm2
        .type   nrm2, @function

nrm2:
        xorpd   %xmm0, %xmm0            # s = 0.0
        xorq    %rax, %rax              # i = 0
        testq   %rdi, %rdi
        jle     .Lsqrt                  # guard: n <= 0 -> sqrt(0)

.Lloop:
        movsd   (%rsi,%rax,8), %xmm1    # xmm1 = x[i]
        mulsd   %xmm1, %xmm1            # xmm1 = x[i]*x[i]
        addsd   %xmm1, %xmm0            # s += x[i]*x[i]
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Lsqrt:
        sqrtsd  %xmm0, %xmm0            # xmm0 = sqrt(s)
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
