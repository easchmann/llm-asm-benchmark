    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    vbroadcastsd %xmm0, %ymm0
    mov %rdi, %r13
    shl $3, %r13            # m*8
    mov %rsi, %r14
    shl $3, %r14            # n*8
    lea (%rdx,%r13), %r12   # &A[(i+1)*m + i], i=0
    xor %r8, %r8            # i
.Louter:
    mov %r12, %r9           # A pointer
    lea (%rcx,%r14), %rax   # row k=i+1 of B
    lea 1(%r8), %r10        # k
.Lk:
    cmp %rdi, %r10
    jge .Lscale
    vbroadcastsd (%r9), %ymm1
    xor %r11, %r11
.Ljv:
    lea 4(%r11), %rbx
    cmp %rsi, %rbx
    jg .Ljt
    vmulpd (%rax,%r11,8), %ymm1, %ymm2
    vaddpd (%rcx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)
    mov %rbx, %r11
    jmp .Ljv
.Ljt:
    cmp %rsi, %r11
    jge .Ljd
    vmovsd (%rax,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rcx,%r11,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%r11,8)
    inc %r11
    jmp .Ljt
.Ljd:
    add %r14, %rax
    add %r13, %r9
    inc %r10
    jmp .Lk
.Lscale:
    xor %r11, %r11
.Lsv:
    lea 4(%r11), %rbx
    cmp %rsi, %rbx
    jg .Lst
    vmulpd (%rcx,%r11,8), %ymm0, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)
    mov %rbx, %r11
    jmp .Lsv
.Lst:
    cmp %rsi, %r11
    jge .Lsd
    vmulsd (%rcx,%r11,8), %xmm0, %xmm2
    vmovsd %xmm2, (%rcx,%r11,8)
    inc %r11
    jmp .Lst
.Lsd:
    add %r14, %rcx
    lea 8(%r12,%r13), %r12
    inc %r8
    cmp %rdi, %r8
    jl .Louter
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
