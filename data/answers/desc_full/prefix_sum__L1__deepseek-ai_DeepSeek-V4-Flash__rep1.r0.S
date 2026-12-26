    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    push %rbx
    mov %rdi, %rbx
    xor %r8, %r8
    xor %rcx, %rcx
.Lloop:
    mov (%rsi,%rcx,8), %rax
    add %rax, %r8
    mov %r8, (%rdx,%rcx,8)
    inc %rcx
    cmp %rbx, %rcx
    jl .Lloop
    pop %rbx
    ret
