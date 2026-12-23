    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    xor    %r8, %r8                # i = 0

.Louter:
    # Compute row pointer: L + i*n
    mov    %r8, %rax
    imul   %rdi, %rax              # i*n
    lea    (%rsi,%rax,8), %r12     # row_ptr

    xorpd  %xmm0, %xmm0            # acc = 0.0
    xor    %r9, %r9                # j = 0

.Linner:
    movsd  (%r12,%r9,8), %xmm1     # L[i][j]
    mulsd  (%rdx,%r9,8), %xmm1     # * x[j]
    addsd  %xmm1, %xmm0            # acc +=
    inc    %r9
    cmp    %r8, %r9                # j <= i?
    jle    .Linner

    movsd  %xmm0, (%rcx,%r8,8)    # y[i] = acc

    inc    %r8
    cmp    %rdi, %r8
    jl     .Louter

    ret
.size trmv, .-trmv
