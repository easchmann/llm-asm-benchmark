    .text
    .globl mm3
    .type mm3, @function

# out[M x N] = X[M x K] * Y[K x N]
# r8=M r9=N r10=K r11=OUT r12=X r13=Y
.macro MATMUL
    lea     (,%r9,8), %rdi          # row stride of N doubles in bytes
    mov     %r11, %rbp              # out row ptr
    mov     %r12, %rsi              # X row ptr
    xor     %r14d, %r14d            # i
1:  # row loop
    cmp     %r8, %r14
    jge     9f
    # zero out row
    vxorpd  %xmm2, %xmm2, %xmm2
    xor     %eax, %eax
2:  cmp     %r9, %rax
    jge     3f
    vmovsd  %xmm2, (%rbp,%rax,8)
    inc     %rax
    jmp     2b
3:  mov     %r13, %rbx              # Y row ptr
    xor     %r15d, %r15d            # k
4:  cmp     %r10, %r15
    jge     8f
    vbroadcastsd (%rsi,%r15,8), %ymm0
    xor     %eax, %eax
5:  lea     4(%rax), %rcx
    cmp     %r9, %rcx
    jg      6f
    vmulpd  (%rbx,%rax,8), %ymm0, %ymm1
    vaddpd  (%rbp,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rax,8)
    add     $4, %rax
    jmp     5b
6:  cmp     %r9, %rax
    jge     7f
    vmulsd  (%rbx,%rax,8), %xmm0, %xmm1
    vaddsd  (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rax,8)
    inc     %rax
    jmp     6b
7:  add     %rdi, %rbx
    inc     %r15
    jmp     4b
8:  add     %rdi, %rbp
    lea     (%rsi,%r10,8), %rsi
    inc     %r14
    jmp     1b
9:
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp
    mov     %rdi, 0(%rsp)           # ni
    mov     %rsi, 8(%rsp)           # nj
    mov     %rdx, 16(%rsp)          # nk
    mov     %rcx, 24(%rsp)          # nl
    mov     %r8, 32(%rsp)           # nm
    mov     %r9, 40(%rsp)           # E

    # E = A * B   (ni x nj, K=nk)
    mov     0(%rsp), %r8
    mov     8(%rsp), %r9
    mov     16(%rsp), %r10
    mov     40(%rsp), %r11
    mov     104(%rsp), %r12
    mov     112(%rsp), %r13
    MATMUL

    # F = C * D   (nj x nl, K=nm)
    mov     8(%rsp), %r8
    mov     24(%rsp), %r9
    mov     32(%rsp), %r10
    mov     120(%rsp), %r11
    mov     128(%rsp), %r12
    mov     136(%rsp), %r13
    MATMUL

    # G = E * F   (ni x nl, K=nj)
    mov     0(%rsp), %r8
    mov     24(%rsp), %r9
    mov     8(%rsp), %r10
    mov     144(%rsp), %r11
    mov     40(%rsp), %r12
    mov     120(%rsp), %r13
    MATMUL

    vzeroupper
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
