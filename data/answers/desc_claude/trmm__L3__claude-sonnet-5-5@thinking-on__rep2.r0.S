.text
.globl trmm
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    vbroadcastsd %xmm0, %ymm0
    movq %rdi, %r12
    shlq $3, %r12            # A row stride in bytes
    movq %rsi, %r13
    shlq $3, %r13            # B row stride in bytes
    movq %rcx, %r10          # pointer to row i of B
    xorl %r8d, %r8d          # i = 0
.Li:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r9         # k = i+1
    movq %r9, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    leaq (%rdx,%rax,8), %rax # &A[(i+1)*m + i]
    leaq (%r10,%r13), %r11   # row k pointer
.Lk:
    cmpq %rdi, %r9
    jge .Lscale
    vbroadcastsd (%rax), %ymm1
    xorl %ebx, %ebx
.Ljv:
    leaq 4(%rbx), %rcx
    cmpq %rsi, %rcx
    jg .Ljt
    vmovupd (%r11,%rbx,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd (%r10,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rbx,8)
    movq %rcx, %rbx
    jmp .Ljv
.Ljt:
    cmpq %rsi, %rbx
    jge .Lknext
    vmovsd (%r11,%rbx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd (%r10,%rbx,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r10,%rbx,8)
    incq %rbx
    jmp .Ljt
.Lknext:
    addq %r12, %rax
    addq %r13, %r11
    incq %r9
    jmp .Lk
.Lscale:
    xorl %ebx, %ebx
.Lsv:
    leaq 4(%rbx), %rcx
    cmpq %rsi, %rcx
    jg .Lst
    vmulpd (%r10,%rbx,8), %ymm0, %ymm3
    vmovupd %ymm3, (%r10,%rbx,8)
    movq %rcx, %rbx
    jmp .Lsv
.Lst:
    cmpq %rsi, %rbx
    jge .Linext
    vmulsd (%r10,%rbx,8), %xmm0, %xmm3
    vmovsd %xmm3, (%r10,%rbx,8)
    incq %rbx
    jmp .Lst
.Linext:
    addq %r13, %r10
    incq %r8
    jmp .Li
.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret
.section .note.GNU-stack,"",@progbits
