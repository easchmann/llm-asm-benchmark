    .text
    .globl trmm
    .type trmm, @function
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
    push %rbx
    push %r12
    push %r13
    vbroadcastsd %xmm0, %ymm0
    lea (,%rsi,8), %rbx        # row bytes of B
    lea (,%rdi,8), %r12        # row bytes of A
    mov %rcx, %r13             # pointer to row i of B
    xor %r8d, %r8d             # i
.Li:
    cmp %rdi, %r8
    jge .Ldone
    xor %r9d, %r9d             # j
.Lj:
    lea 4(%r9), %rax
    cmp %rsi, %rax
    jg .Ljtail
    # vector block
    vmovupd (%r13,%r9,8), %ymm3
    lea (%rdx,%r8,8), %r11
    add %r12, %r11             # &A[(i+1)*m+i]
    lea (%r13,%r9,8), %rax
    add %rbx, %rax             # &B[(i+1)*n+j]
    lea 1(%r8), %r10
.Lkv:
    cmp %rdi, %r10
    jge .Lkvend
    vbroadcastsd (%r11), %ymm1
    vmulpd (%rax), %ymm1, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    add %r12, %r11
    add %rbx, %rax
    inc %r10
    jmp .Lkv
.Lkvend:
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r9,8)
    add $4, %r9
    jmp .Lj
.Ljtail:
    cmp %rsi, %r9
    jge .Linext
    vmovsd (%r13,%r9,8), %xmm3
    lea (%rdx,%r8,8), %r11
    add %r12, %r11
    lea (%r13,%r9,8), %rax
    add %rbx, %rax
    lea 1(%r8), %r10
.Lkt:
    cmp %rdi, %r10
    jge .Lktend
    vmovsd (%r11), %xmm1
    vmulsd (%rax), %xmm1, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    add %r12, %r11
    add %rbx, %rax
    inc %r10
    jmp .Lkt
.Lktend:
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r13,%r9,8)
    inc %r9
    jmp .Ljtail
.Linext:
    inc %r8
    add %rbx, %r13
    jmp .Li
.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
