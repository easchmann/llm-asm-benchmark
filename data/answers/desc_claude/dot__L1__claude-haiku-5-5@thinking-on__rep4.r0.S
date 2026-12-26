    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns s in xmm0

dot:
    xorpd   %xmm0, %xmm0            # s = 0.0
    xorl    %ecx, %ecx              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0 (not expected): return 0.0

.Lloop:
    movsd   (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    mulsd   (%rdx,%rcx,8), %xmm1    # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0            # s += x[i] * y[i]
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
