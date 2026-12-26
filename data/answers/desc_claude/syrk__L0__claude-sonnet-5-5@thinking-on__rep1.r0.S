    .text
    .globl syrk
    .type syrk, @function
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    movq    %rdx, %r11          # r11 = current C row pointer
    movq    %rcx, %rax          # rax = current A row i pointer
    xorq    %r8, %r8            # i = 0
.Li:
    movq    %rcx, %r10          # r10 = A row j pointer (j = 0)
    xorq    %r9, %r9            # j = 0
.Lj:
    movsd   (%r11,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2        # c *= beta
    xorl    %edx, %edx          # k = 0
.Lk:
    movsd   (%rax,%rdx,8), %xmm3
    mulsd   %xmm0, %xmm3        # alpha * A[i][k]
    mulsd   (%r10,%rdx,8), %xmm3 # * A[j][k]
    addsd   %xmm3, %xmm2
    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lk
    movsd   %xmm2, (%r11,%r9,8)
    leaq    (%r10,%rsi,8), %r10
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj
    leaq    (%rax,%rsi,8), %rax
    leaq    (%r11,%rdi,8), %r11
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
