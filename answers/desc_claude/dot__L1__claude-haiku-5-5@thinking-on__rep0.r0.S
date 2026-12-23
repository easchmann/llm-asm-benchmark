    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   n   : %rdi
#   x   : %rsi
#   y   : %rdx
# returns in %xmm0

dot:
    xorpd   %xmm0, %xmm0        # s = 0.0
    xorl    %eax, %eax          # i = 0
    testq   %rdi, %rdi
    jle     .Ldone              # n <= 0 (not expected, but safe)

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    # xmm1 = x[i]
    mulsd   (%rdx,%rax,8), %xmm1    # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0            # s += x[i] * y[i]
    addq    $1, %rax                # i++
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
