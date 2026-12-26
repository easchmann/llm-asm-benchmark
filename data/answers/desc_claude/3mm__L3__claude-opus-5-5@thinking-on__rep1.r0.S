    .text
    .globl mm3
    .type mm3, @function

# Registers used by MATMUL:
#   r12 = M, r13 = N, r14 = K, r15 = out, rbx = X, rbp = Y
# Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm3
.macro MATMUL
    mov     %r13, %r11
    shl     $3, %r11            # r11 = N*8 (row stride of out and Y)
    mov     %r14, %rcx
    shl     $3, %rcx            # rcx = K*8 (row stride of X)
    xor     %r8, %r8            # i = 0
.Li\@:
    cmp     %r12, %r8
    jge     .Ldone\@
    # zero the output row
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
.Lz4\@:
    lea     4(%rax), %rdx
    cmp     %r13, %rdx
    jg      .Lz1\@
    vmovupd %ymm0, (%r15,%rax,8)
    mov     %rdx, %rax
    jmp     .Lz4\@
.Lz1\@:
    cmp     %r13, %rax
    jge     .Lzend\@
    vmovsd  %xmm0, (%r15,%rax,8)
    inc     %rax
    jmp     .Lz1\@
.Lzend\@:
    xor     %r9, %r9            # k = 0
    mov     %rbp, %r10          # r10 = &Y[0][0]
.Lk\@:
    cmp     %r14, %r9
    jge     .Lkend\@
    vbroadcastsd (%rbx,%r9,8), %ymm1
    xor     %rax, %rax
.Lj4\@:
    lea     4(%rax), %rdx
    cmp     %r13, %rdx
    jg      .Lj1\@
    vmulpd  (%r10,%rax,8), %ymm1, %ymm2
    vaddpd  (%r15,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%r15,%rax,8)
    mov     %rdx, %rax
    jmp     .Lj4\@
.Lj1\@:
    cmp     %r13, %rax
    jge     .Ljend\@
    vmulsd  (%r10,%rax,8), %xmm1, %xmm2
    vaddsd  (%r15,%rax,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%r15,%rax,8)
    inc     %rax
    jmp     .Lj1\@
.Ljend\@:
    add     %r11, %r10          # next row of Y
    inc     %r9
    jmp     .Lk\@
.Lkend\@:
    add     %rcx, %rbx          # next row of X
    add     %r11, %r15          # next row of out
    inc     %r8
    jmp     .Li\@
.Ldone\@:
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp
    # locals: 0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E
    # stack args: 104 A, 112 B, 120 F, 128 C, 136 D, 144 G
    mov     %rdi, 0(%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rdx, 16(%rsp)
    mov     %rcx, 24(%rsp)
    mov     %r8, 32(%rsp)
    mov     %r9, 40(%rsp)

    # E = A * B : M=ni, N=nj, K=nk
    mov     0(%rsp), %r12
    mov     8(%rsp), %r13
    mov     16(%rsp), %r14
    mov     40(%rsp), %r15
    mov     104(%rsp), %rbx
    mov     112(%rsp), %rbp
    MATMUL

    # F = C * D : M=nj, N=nl, K=nm
    mov     8(%rsp), %r12
    mov     24(%rsp), %r13
    mov     32(%rsp), %r14
    mov     120(%rsp), %r15
    mov     128(%rsp), %rbx
    mov     136(%rsp), %rbp
    MATMUL

    # G = E * F : M=ni, N=nl, K=nj
    mov     0(%rsp), %r12
    mov     24(%rsp), %r13
    mov     8(%rsp), %r14
    mov     144(%rsp), %r15
    mov     40(%rsp), %rbx
    mov     120(%rsp), %rbp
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
