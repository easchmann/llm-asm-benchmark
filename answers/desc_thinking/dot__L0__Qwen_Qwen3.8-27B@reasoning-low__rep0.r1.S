.globl dot
.type dot, @function

dot:
    # %rdi = n, %rsi = x, %rdx = y
    # Returns result in %xmm0

    xorpd   %xmm0, %xmm0            # s = 0.0
    xorl    %ecx, %ecx              # i = 0

    .align 4
.Lloop:
    movsd   (%rsi,%rcx,8), %xmm1   # xmm1 = x[i]
    mulsd   (%rdx,%rcx,8), %xmm1   # xmm1 = x[i] * y[i]
    addsd   %xmm1, %xmm0           # s += x[i] * y[i]
    incq    %rcx
    cmpq    %rdi, %rcx
    jne     .Lloop

    ret
