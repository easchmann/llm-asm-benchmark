# double dot(long n, const double *x, const double *y)
# System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.

    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0            # s = 0.0
    xorl    %eax, %eax              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # guard: if n <= 0, return 0.0

.Lloop:
    movsd   (%rsi,%rax,8), %xmm1    # xmm1 = x[i]
    mulsd   (%rdx,%rax,8), %xmm1    # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0            # s += xmm1
    incq    %rax                    # i++
    cmpq    %rdi, %rax
    jne     .Lloop

.Ldone:
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
