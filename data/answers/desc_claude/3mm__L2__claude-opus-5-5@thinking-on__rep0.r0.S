    .text

# Matrix multiply: X (m x n) = P (m x k) * Q (k x n), all row-major.
# Inputs: r8 = m, r9 = n, rcx = k, rdi = X, rsi = P, rdx = Q
# Clobbers: rax, rbx, rbp, r10-r14, ymm0-ymm2
.macro MMUL
    mov     %r9, %r13
    shl     $3, %r13                # row stride of X and Q in bytes
    mov     %rdi, %rbx              # X row pointer
    mov     %rsi, %rbp              # P row pointer
    mov     %r8, %r10               # row counter
.Li\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.Lz4\@:
    lea     4(%rax), %r14
    cmp     %r9, %r14
    ja      .Lz1\@
    vmovupd %ymm0, (%rbx,%rax,8)
    mov     %r14, %rax
    jmp     .Lz4\@
.Lz1\@:
    cmp     %r9, %rax
    jae     .Lzd\@
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lz1\@
.Lzd\@:
    xor     %r11d, %r11d            # kk
    mov     %rdx, %r12              # Q row pointer
.Lk\@:
    vbroadcastsd (%rbp,%r11,8), %ymm1
    xor     %eax, %eax
.Lj4\@:
    lea     4(%rax), %r14
    cmp     %r9, %r14
    ja      .Lj1\@
    vmulpd  (%r12,%rax,8), %ymm1, %ymm2
    vaddpd  (%rbx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rax,8)
    mov     %r14, %rax
    jmp     .Lj4\@
.Lj1\@:
    cmp     %r9, %rax
    jae     .Ljd\@
    vmulsd  (%r12,%rax,8), %xmm1, %xmm2
    vaddsd  (%rbx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lj1\@
.Ljd\@:
    add     %r13, %r12
    inc     %r11
    cmp     %rcx, %r11
    jb      .Lk\@
    add     %r13, %rbx
    lea     (%rbp,%rcx,8), %rbp
    dec     %r10
    jnz     .Li\@
.endm

    .globl  mm3
    .type   mm3, @function
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp
    # saved: ni 0, nj 8, nk 16, nl 24, nm 32, E 40
    # stack args: A 112, B 120, F 128, C 136, D 144, G 152
    mov     %rdi, 0(%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rdx, 16(%rsp)
    mov     %rcx, 24(%rsp)
    mov     %r8, 32(%rsp)
    mov     %r9, 40(%rsp)

    # E = A * B   (ni x nj, inner nk)
    mov     0(%rsp), %r8
    mov     8(%rsp), %r9
    mov     16(%rsp), %rcx
    mov     40(%rsp), %rdi
    mov     112(%rsp), %rsi
    mov     120(%rsp), %rdx
    MMUL

    # F = C * D   (nj x nl, inner nm)
    mov     8(%rsp), %r8
    mov     24(%rsp), %r9
    mov     32(%rsp), %rcx
    mov     128(%rsp), %rdi
    mov     136(%rsp), %rsi
    mov     144(%rsp), %rdx
    MMUL

    # G = E * F   (ni x nl, inner nj)
    mov     0(%rsp), %r8
    mov     24(%rsp), %r9
    mov     8(%rsp), %rcx
    mov     152(%rsp), %rdi
    mov     40(%rsp), %rsi
    mov     128(%rsp), %rdx
    MMUL

    vzeroupper
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
