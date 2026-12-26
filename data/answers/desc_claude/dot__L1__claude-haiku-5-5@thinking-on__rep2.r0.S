# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y ; result in xmm0

        .text
        .globl  dot
        .type   dot, @function

dot:
        xorpd   %xmm0, %xmm0            # s = 0.0
        xorq    %rcx, %rcx              # i = 0
        testq   %rdi, %rdi
        jle     .Ldone                  # n <= 0: return 0.0 (n >= 1 is guaranteed anyway)

.Lloop:
        movsd   (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
        mulsd   (%rdx,%rcx,8), %xmm1    # xmm1 = x[i] * y[i]
        addsd   %xmm1, %xmm0            # s += x[i] * y[i]
        addq    $1, %rcx                # i++
        cmpq    %rdi, %rcx
        jb      .Lloop                  # while i < n

.Ldone:
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
