    .text
    .globl mm3
    .type mm3, @function

# Z[MxN] = X[MxK] * Y[KxN]
# Inputs: r8=M r9=N r10=K r11=X r12=Y r13=Z
# Clobbers: rax rbx rcx rdx rsi rdi rbp
.macro MATMUL
    xor %eax, %eax                  # i
.Li\@:
    cmp %r8, %rax
    jge .Ldone\@
    mov %rax, %rdx
    imul %r9, %rdx
    lea (%r13,%rdx,8), %rdx         # row ptr of Z
    xor %ecx, %ecx
.Lz\@:
    cmp %r9, %rcx
    jge .Lzd\@
    movq $0, (%rdx,%rcx,8)
    inc %rcx
    jmp .Lz\@
.Lzd\@:
    xor %ebx, %ebx                  # k
.Lk\@:
    cmp %r10, %rbx
    jge .Lkd\@
    mov %rax, %rsi
    imul %r10, %rsi
    add %rbx, %rsi
    vbroadcastsd (%r11,%rsi,8), %ymm0
    mov %rbx, %rdi
    imul %r9, %rdi
    lea (%r12,%rdi,8), %rdi         # row ptr of Y
    xor %ecx, %ecx
.Lv\@:
    lea 4(%rcx), %rbp
    cmp %r9, %rbp
    jg .Lt\@
    vmovupd (%rdi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    add $4, %rcx
    jmp .Lv\@
.Lt\@:
    cmp %r9, %rcx
    jge .Ltd\@
    vmovsd (%rdi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)
    inc %rcx
    jmp .Lt\@
.Ltd\@:
    inc %rbx
    jmp .Lk\@
.Lkd\@:
    inc %rax
    jmp .Li\@
.Ldone\@:
.endm

mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $56, %rsp
    mov %rdi, 0(%rsp)               # ni
    mov %rsi, 8(%rsp)               # nj
    mov %rdx, 16(%rsp)              # nk
    mov %rcx, 24(%rsp)              # nl
    mov %r8, 32(%rsp)               # nm
    mov %r9, 40(%rsp)               # E

    # E = A * B   (ni x nj, K=nk)
    mov 0(%rsp), %r8
    mov 8(%rsp), %r9
    mov 16(%rsp), %r10
    mov 112(%rsp), %r11
    mov 120(%rsp), %r12
    mov 40(%rsp), %r13
    MATMUL

    # F = C * D   (nj x nl, K=nm)
    mov 8(%rsp), %r8
    mov 24(%rsp), %r9
    mov 32(%rsp), %r10
    mov 136(%rsp), %r11
    mov 144(%rsp), %r12
    mov 128(%rsp), %r13
    MATMUL

    # G = E * F   (ni x nl, K=nj)
    mov 0(%rsp), %r8
    mov 24(%rsp), %r9
    mov 8(%rsp), %r10
    mov 40(%rsp), %r11
    mov 128(%rsp), %r12
    mov 152(%rsp), %r13
    MATMUL

    vzeroupper
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
