    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    mov %rdi, %r8            # rows remaining (including current)
    shl $3, %rdi             # m*8 : A row stride
    shl $3, %rsi             # n*8 : B row stride
    mov %rcx, %rbx           # pointer to B row i
    lea (%rdx,%rdi), %r12    # &A[(i+1)*m + i], i=0
.Louter:
    xor %r9d, %r9d           # byte offset of j
.Ljloop:
    cmp %rsi, %r9
    jae .Lnextrow
    movsd (%rbx,%r9), %xmm1
    mov %r12, %r11
    lea (%rbx,%rsi), %rax
    add %r9, %rax
    lea -1(%r8), %r10
.Lkloop:
    test %r10, %r10
    jz .Lkdone
    movsd (%r11), %xmm2
    mulsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    add %rdi, %r11
    add %rsi, %rax
    dec %r10
    jmp .Lkloop
.Lkdone:
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r9)
    add $8, %r9
    jmp .Ljloop
.Lnextrow:
    add %rsi, %rbx
    lea 8(%r12,%rdi), %r12
    dec %r8
    jnz .Louter
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
