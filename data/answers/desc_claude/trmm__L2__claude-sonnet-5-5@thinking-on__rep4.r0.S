    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    vbroadcastsd %xmm0, %ymm1
    lea (,%rdi,8), %r12          # A row stride in bytes
    lea (,%rsi,8), %r13          # B row stride in bytes
    mov %rcx, %r11               # pointer to B row i
    lea (%rdx,%r12), %r14        # &A[i+1][i] for i = 0
    xor %r8d, %r8d
.Liloop:
    cmp %rdi, %r8
    jge .Ldone
    mov %rdi, %rbx
    sub %r8, %rbx
    dec %rbx                     # number of k iterations = m-i-1
    xor %r9d, %r9d
.Lj4:
    lea 4(%r9), %rax
    cmp %rsi, %rax
    jg .Ljtail
    vmovupd (%r11,%r9,8), %ymm2
    mov %r14, %r10
    lea (%r11,%r9,8), %rax
    add %r13, %rax
    mov %rbx, %rdx
.Lk4:
    test %rdx, %rdx
    jz .Lk4end
    vbroadcastsd (%r10), %ymm3
    vmulpd (%rax), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add %r12, %r10
    add %r13, %rax
    dec %rdx
    jmp .Lk4
.Lk4end:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r9,8)
    add $4, %r9
    jmp .Lj4
.Ljtail:
    cmp %rsi, %r9
    jge .Ljdone
    vmovsd (%r11,%r9,8), %xmm2
    mov %r14, %r10
    lea (%r11,%r9,8), %rax
    add %r13, %rax
    mov %rbx, %rdx
.Lk1:
    test %rdx, %rdx
    jz .Lk1end
    vmovsd (%r10), %xmm3
    vmulsd (%rax), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add %r12, %r10
    add %r13, %rax
    dec %rdx
    jmp .Lk1
.Lk1end:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%r9,8)
    inc %r9
    jmp .Ljtail
.Ljdone:
    add %r13, %r11
    lea 8(%r14,%r12), %r14
    inc %r8
    jmp .Liloop
.Ldone:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
