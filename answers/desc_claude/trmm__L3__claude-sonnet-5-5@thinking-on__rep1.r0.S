    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    push %r13
    lea (,%rdi,8), %r10        # m*8 (stride of A rows)
    lea (,%rsi,8), %r11        # n*8 (stride of B rows)
    mov %rcx, %rbx             # rbx = pointer to B row i
    add %r10, %rdx             # rdx = &A[(i+1)*m + i], i = 0
    xor %r8, %r8               # i = 0
.Li:
    cmp %rdi, %r8
    jge .Ldone
    mov %rdi, %r12
    sub %r8, %r12
    dec %r12                   # r12 = m-1-i
    xor %r9, %r9               # j = 0
.Lj:
    cmp %rsi, %r9
    jge .Lnexti
    movsd (%rbx,%r9,8), %xmm1  # acc = B[i][j]
    mov %rdx, %rax             # running A pointer
    lea (%rbx,%r11), %rcx
    lea (%rcx,%r9,8), %rcx     # running B pointer = &B[i+1][j]
    mov %r12, %r13
.Lk:
    test %r13, %r13
    jz .Lkend
    movsd (%rax), %xmm2
    mulsd (%rcx), %xmm2
    addsd %xmm2, %xmm1
    add %r10, %rax
    add %r11, %rcx
    dec %r13
    jmp .Lk
.Lkend:
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r9,8)
    inc %r9
    jmp .Lj
.Lnexti:
    add %r11, %rbx
    add %r10, %rdx
    add $8, %rdx
    inc %r8
    jmp .Li
.Ldone:
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
