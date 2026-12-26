    .text
    .globl mm3
    .type mm3, @function

# MATMUL: Out[M x N] = X[M x K] * Y[K x N]
# r10=M, r11=N, r12=K, r13=X, r14=Y, r15=Out
.macro MATMUL
    lea     0(,%r11,8), %rbp
    mov     %r15, %rbx
    mov     %r13, %rcx
    xor     %eax, %eax
.Li\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %edi, %edi
.Lzv\@:
    lea     4(%rdi), %r8
    cmp     %r11, %r8
    jg      .Lzs\@
    vmovupd %ymm0, (%rbx,%rdi,8)
    mov     %r8, %rdi
    jmp     .Lzv\@
.Lzs\@:
    cmp     %r11, %rdi
    jge     .Lzd\@
    movq    $0, (%rbx,%rdi,8)
    inc     %rdi
    jmp     .Lzs\@
.Lzd\@:
    xor     %edx, %edx
    mov     %r14, %rsi
.Lk\@:
    vbroadcastsd (%rcx,%rdx,8), %ymm1
    xor     %edi, %edi
.Ljv\@:
    lea     4(%rdi), %r8
    cmp     %r11, %r8
    jg      .Ljs\@
    vmulpd  (%rsi,%rdi,8), %ymm1, %ymm2
    vaddpd  (%rbx,%rdi,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rdi,8)
    mov     %r8, %rdi
    jmp     .Ljv\@
.Ljs\@:
    cmp     %r11, %rdi
    jge     .Ljd\@
    vmulsd  (%rsi,%rdi,8), %xmm1, %xmm2
    vaddsd  (%rbx,%rdi,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rdi,8)
    inc     %rdi
    jmp     .Ljs\@
.Ljd\@:
    add     %rbp, %rsi
    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lk\@
    add     %rbp, %rbx
    lea     (%rcx,%r12,8), %rcx
    inc     %rax
    cmp     %r10, %rax
    jl      .Li\@
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp
    # saved args
    mov     %rdi, 0(%rsp)      # ni
    mov     %rsi, 8(%rsp)      # nj
    mov     %rdx, 16(%rsp)     # nk
    mov     %rcx, 24(%rsp)     # nl
    mov     %r8, 32(%rsp)      # nm
    mov     %r9, 40(%rsp)      # E
    # stack args: A=104, B=112, F=120, C=128, D=136, G=144

    # E = A * B : M=ni, N=nj, K=nk
    mov     0(%rsp), %r10
    mov     8(%rsp), %r11
    mov     16(%rsp), %r12
    mov     104(%rsp), %r13
    mov     112(%rsp), %r14
    mov     40(%rsp), %r15
    MATMUL

    # F = C * D : M=nj, N=nl, K=nm
    mov     8(%rsp), %r10
    mov     24(%rsp), %r11
    mov     32(%rsp), %r12
    mov     128(%rsp), %r13
    mov     136(%rsp), %r14
    mov     120(%rsp), %r15
    MATMUL

    # G = E * F : M=ni, N=nl, K=nj
    mov     0(%rsp), %r10
    mov     24(%rsp), %r11
    mov     8(%rsp), %r12
    mov     40(%rsp), %r13
    mov     120(%rsp), %r14
    mov     144(%rsp), %r15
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
