    .text
    .globl mm3
    .type mm3, @function

# internal helper: Z[MxN] = X[MxK] * Y[KxN]
# rdi=M rsi=N rdx=K rcx=X r8=Y r9=Z
mmk_helper:
    push %rbx
    push %rbp
    push %r12
    xor %r10, %r10
.Li:
    cmp %rdi, %r10
    jge .Ldone
    mov %r10, %rax
    imul %rsi, %rax
    lea (%r9,%rax,8), %r11
    xor %r12, %r12
.Lz:
    cmp %rsi, %r12
    jge .Lzd
    movq $0, (%r11,%r12,8)
    inc %r12
    jmp .Lz
.Lzd:
    xor %rbx, %rbx
    mov %r8, %rbp
.Lk:
    cmp %rdx, %rbx
    jge .Lkd
    mov %r10, %rax
    imul %rdx, %rax
    add %rbx, %rax
    vbroadcastsd (%rcx,%rax,8), %ymm0
    xor %r12, %r12
.Lv:
    lea 4(%r12), %rax
    cmp %rsi, %rax
    jg .Lt
    vmulpd (%rbp,%r12,8), %ymm0, %ymm1
    vaddpd (%r11,%r12,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r12,8)
    add $4, %r12
    jmp .Lv
.Lt:
    cmp %rsi, %r12
    jge .Ltd
    vmulsd (%rbp,%r12,8), %xmm0, %xmm1
    vaddsd (%r11,%r12,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%r12,8)
    inc %r12
    jmp .Lt
.Ltd:
    lea (%rbp,%rsi,8), %rbp
    inc %rbx
    jmp .Lk
.Lkd:
    inc %r10
    jmp .Li
.Ldone:
    vzeroupper
    pop %r12
    pop %rbp
    pop %rbx
    ret

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # stack args: A 56, B 64, F 72, C 80, D 88, G 96
    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rcx, %r14      # nl
    mov %r8, %rbx       # nm
    mov %r9, %r15       # E

    # E = A*B
    mov %r12, %rdi
    mov %r13, %rsi
    # rdx = nk
    mov 56(%rsp), %rcx
    mov 64(%rsp), %r8
    mov %r15, %r9
    call mmk_helper

    # F = C*D
    mov %r13, %rdi
    mov %r14, %rsi
    mov %rbx, %rdx
    mov 80(%rsp), %rcx
    mov 88(%rsp), %r8
    mov 72(%rsp), %r9
    call mmk_helper

    # G = E*F
    mov %r12, %rdi
    mov %r14, %rsi
    mov %r13, %rdx
    mov %r15, %rcx
    mov 72(%rsp), %r8
    mov 96(%rsp), %r9
    call mmk_helper

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
