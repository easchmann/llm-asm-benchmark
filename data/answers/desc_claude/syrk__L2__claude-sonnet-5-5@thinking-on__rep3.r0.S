    .text
    .globl syrk
    .type syrk, @function
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    shlq    $3, %rsi                # rsi = row length of A in bytes
    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r11              # r11 = pointer to row i of A
.Li_loop:
    movq    %rcx, %rax              # rax = pointer to row j of A (j = 0)
    xorq    %r9, %r9                # j = 0
.Lj_loop:
    vxorpd  %xmm2, %xmm2, %xmm2
    xorq    %r10, %r10
.Lk_loop:
    vmovsd  (%r11,%r10), %xmm3
    vmulsd  (%rax,%r10), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r10
    cmpq    %rsi, %r10
    jl      .Lk_loop
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sum
    vmovsd  (%rdx,%r9,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * C
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r9,8)
    addq    %rsi, %rax
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj_loop
    addq    %rsi, %r11
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
