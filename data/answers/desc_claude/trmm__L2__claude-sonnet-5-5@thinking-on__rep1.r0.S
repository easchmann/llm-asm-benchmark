    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    vbroadcastsd %xmm0, %ymm0
    mov %rsi, %rbx
    shl $3, %rbx              # row stride of B in bytes
    xor %r8, %r8              # i
    mov %rcx, %r9             # pointer to row i of B
.Liloop:
    cmp %rdi, %r8
    jge .Ldone
    lea 1(%r8), %rax
    mov %rdi, %r10
    sub %rax, %r10            # r10 = m-1-i
    imul %rdi, %rax
    add %r8, %rax
    lea (%rdx,%rax,8), %r11   # &A[(i+1)*m+i]
    lea (%r9,%rbx), %rax      # row k = i+1
.Lkloop:
    test %r10, %r10
    jle .Lscale
    vbroadcastsd (%r11), %ymm1
    xor %r12, %r12
.Lkv:
    lea 4(%r12), %rcx
    cmp %rsi, %rcx
    jg .Lkt
    vmovupd (%rax,%r12,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r9,%r12,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%r12,8)
    mov %rcx, %r12
    jmp .Lkv
.Lkt:
    cmp %rsi, %r12
    jge .Lknext
    vmovsd (%rax,%r12,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r9,%r12,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r12,8)
    inc %r12
    jmp .Lkt
.Lknext:
    lea (%r11,%rdi,8), %r11
    add %rbx, %rax
    dec %r10
    jmp .Lkloop
.Lscale:
    xor %r12, %r12
.Lsv:
    lea 4(%r12), %rcx
    cmp %rsi, %rcx
    jg .Lst
    vmulpd (%r9,%r12,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%r12,8)
    mov %rcx, %r12
    jmp .Lsv
.Lst:
    cmp %rsi, %r12
    jge .Linext
    vmulsd (%r9,%r12,8), %xmm0, %xmm2
    vmovsd %xmm2, (%r9,%r12,8)
    inc %r12
    jmp .Lst
.Linext:
    add %rbx, %r9
    inc %r8
    jmp .Liloop
.Ldone:
    vzeroupper
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
