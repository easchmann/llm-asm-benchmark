    .text
    .globl dot
    .type  dot, @function

# double dot(long n, const double *x, const double *y)
#   n   -> %rdi
#   x   -> %rsi
#   y   -> %rdx
# returns in %xmm0

dot:
    xorpd   %xmm0, %xmm0            # s = 0.0
    xorl    %eax, %eax              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: return 0.0 (n >= 1 per spec, guard anyway)

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    # xmm1 = x[i]
    mulsd   (%rdx,%rax,8), %xmm1    # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0            # s += x[i] * y[i]
    incq    %rax                    # i++
    cmpq    %rdi, %rax
    jl      .Lloop                  # while (i < n)

.Ldone:
    ret

    .size  dot, .-dot

    .section .note.GNU-stack,"",@progbits
