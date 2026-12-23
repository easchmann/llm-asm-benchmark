    .text
    .globl dot
    .type  dot, @function

# double dot(long n, const double *x, const double *y)
#   n   -> %rdi
#   x   -> %rsi
#   y   -> %rdx
# returns in %xmm0

dot:
    xorpd   %xmm0, %xmm0        # s = 0.0
    xorq    %rax, %rax          # i = 0

.Lloop:
    cmpq    %rdi, %rax          # i < n ?
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm1   # xmm1 = x[i]
    mulsd   (%rdx,%rax,8), %xmm1   # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0           # s += product
    incq    %rax                   # i++
    jmp     .Lloop

.Ldone:
    ret

    .size  dot, .-dot

    .section .note.GNU-stack,"",@progbits
