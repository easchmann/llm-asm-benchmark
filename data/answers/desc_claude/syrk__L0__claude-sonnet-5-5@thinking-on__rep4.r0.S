    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    xorl    %r8d, %r8d              # i = 0
    movq    %rdx, %r10              # row pointer into C
    movq    %rcx, %r11              # row pointer into A (row i)
.Li_loop:
    xorl    %r9d, %r9d              # j = 0
    movq    %rcx, %rbx              # row pointer into A (row j)
.Lj_loop:
    movsd   (%r10,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2            # C *= beta
    xorl    %eax, %eax
.Lk_loop:
    movsd   (%r11,%rax,8), %xmm3
    mulsd   %xmm0, %xmm3            # alpha * A[i,k]
    mulsd   (%rbx,%rax,8), %xmm3    # * A[j,k]
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lk_loop
    movsd   %xmm2, (%r10,%r9,8)
    leaq    (%rbx,%rsi,8), %rbx
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj_loop
    leaq    (%r10,%rdi,8), %r10
    leaq    (%r11,%rsi,8), %r11
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
