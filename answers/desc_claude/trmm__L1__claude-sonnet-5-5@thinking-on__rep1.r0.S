    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    lea (,%rsi,8), %rbx          # row stride of B in bytes
    lea (,%rdi,8), %r12          # row stride of A in bytes
    vbroadcastsd %xmm0, %ymm1    # alpha in all lanes
    mov %rcx, %r13               # pointer to B row i
    lea (%rdx,%r12), %r14        # pointer to A[i+1][i]
    xor %r8d, %r8d               # i
.Li:
    cmp %rdi, %r8
    jge .Ldone
    xor %r9d, %r9d               # j
.Lj4:
    lea 4(%r9), %rax
    cmp %rsi, %rax
    jg .Ljs
    vmovupd (%r13,%r9,8), %ymm2
    mov %r14, %r11
    lea (%r13,%rbx), %rax
    lea (%rax,%r9,8), %rax
    lea 1(%r8), %r10
.Lk4:
    cmp %rdi, %r10
    jge .Lk4d
    vbroadcastsd (%r11), %ymm3
    vmulpd (%rax), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add %r12, %r11
    add %rbx, %rax
    inc %r10
    jmp .Lk4
.Lk4d:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r9,8)
    add $4, %r9
    jmp .Lj4
.Ljs:
    cmp %rsi, %r9
    jge .Lnexti
    vmovsd (%r13,%r9,8), %xmm2
    mov %r14, %r11
    lea (%r13,%rbx), %rax
    lea (%rax,%r9,8), %rax
    lea 1(%r8), %r10
.Lks:
    cmp %rdi, %r10
    jge .Lksd
    vmovsd (%r11), %xmm3
    vmulsd (%rax), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add %r12, %r11
    add %rbx, %rax
    inc %r10
    jmp .Lks
.Lksd:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%r9,8)
    inc %r9
    jmp .Ljs
.Lnexti:
    inc %r8
    add %rbx, %r13
    lea 8(%r14,%r12), %r14
    jmp .Li
.Ldone:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
