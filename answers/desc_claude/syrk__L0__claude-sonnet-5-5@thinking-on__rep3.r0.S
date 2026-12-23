    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    movq    %rdx, %r9            # Crow
    leaq    (,%rdi,8), %rdx      # C row stride in bytes
    leaq    (,%rsi,8), %r11      # A row stride in bytes
    movq    %rcx, %r10           # Arow
    xorq    %r8, %r8             # i
.Li:
    xorl    %eax, %eax
.Lscale:
    movsd   (%r9,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jle     .Lscale
    xorl    %ebx, %ebx           # k
.Lk:
    movsd   (%r10,%rbx,8), %xmm2
    mulsd   %xmm0, %xmm2         # t = alpha*A[i,k]
    leaq    (%rcx,%rbx,8), %r12  # &A[0,k]
    xorl    %eax, %eax
.Lj:
    movsd   (%r12), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r9,%rax,8), %xmm3
    movsd   %xmm3, (%r9,%rax,8)
    addq    %r11, %r12
    incq    %rax
    cmpq    %r8, %rax
    jle     .Lj
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lk
    addq    %rdx, %r9
    addq    %r11, %r10
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
