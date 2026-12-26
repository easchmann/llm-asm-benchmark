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
    lea    (%rsi,%rax,8), %r9      # row_ptr (use r9, caller-saved)

    xorpd  %xmm0, %xmm0            # acc = 0.0
    xor    %r10, %r10              # j = 0 (use r10, caller-saved)

.Linner:
    movsd  (%r9,%r10,8), %xmm1     # L[i][j]
    mulsd  (%rdx,%r10,8), %xmm1    # * x[j]
    addsd  %xmm1, %xmm0            # acc +=
    inc    %r10
    cmp    %r8, %r10               # j <= i?
    jle    .Linner

    movsd  %xmm0, (%rcx,%r8,8)     # y[i] = acc

    inc    %r8
    cmp    %rdi, %r8
    jl     .Louter

    ret
.size trmv, .-trmv
