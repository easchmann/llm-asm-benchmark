    .text
    .globl syrk
    .type syrk, @function
syrk:
    push %rbx
    push %r12
    push %r13
    mov %rdx, %rbx            # C row pointer
    lea 0(,%rdi,8), %rdx      # C row stride in bytes
    lea 0(,%rsi,8), %r12      # A row stride in bytes
    mov %rcx, %rax            # Ai pointer
    xor %r8d, %r8d            # i
.Li:
    cmp %rdi, %r8
    jge .Ldone
    xor %r9d, %r9d            # j
    mov %rcx, %r11            # Aj pointer
.Lj:
    cmp %r8, %r9
    jg .LnextI
    vxorpd %ymm2, %ymm2, %ymm2
    xor %r10d, %r10d          # k
.Lk4:
    lea 4(%r10), %r13
    cmp %rsi, %r13
    jg .Lred
    vmovupd (%rax,%r10,8), %ymm3
    vmulpd (%r11,%r10,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    mov %r13, %r10
    jmp .Lk4
.Lred:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Lk1:
    cmp %rsi, %r10
    jge .Lfin
    vmovsd (%rax,%r10,8), %xmm3
    vmulsd (%r11,%r10,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc %r10
    jmp .Lk1
.Lfin:
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rbx,%r9,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%r9,8)
    inc %r9
    add %r12, %r11
    jmp .Lj
.LnextI:
    add %r12, %rax
    add %rdx, %rbx
    inc %r8
    jmp .Li
.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
