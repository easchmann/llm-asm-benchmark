    .text
    .globl mm3
    .type mm3, @function

# Out (M x N) = X (M x K) * Y (K x N)
# r10=M, r11=N, r12=K, r13=Out, r14=X, r15=Y
.macro MATMUL
    mov     %r13, %rdi              # out row ptr
    mov     %r14, %rsi              # X row ptr
    lea     (,%r11,8), %r9          # N*8
    lea     (,%r12,8), %rdx         # K*8
    xor     %eax, %eax              # i
.Li\@:
    # zero output row
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx
.Lz4\@:
    lea     4(%rcx), %rbp
    cmp     %r11, %rbp
    jg      .Lz1\@
    vmovupd %ymm0, (%rdi,%rcx,8)
    mov     %rbp, %rcx
    jmp     .Lz4\@
.Lz1\@:
    cmp     %r11, %rcx
    jge     .Lzd\@
    vmovsd  %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lz1\@
.Lzd\@:
    mov     %r15, %r8               # Y row ptr
    xor     %ebx, %ebx              # k
.Lk\@:
    vbroadcastsd (%rsi,%rbx,8), %ymm1
    xor     %ecx, %ecx
.Lj16\@:
    lea     16(%rcx), %rbp
    cmp     %r11, %rbp
    jg      .Lj4\@
    vmulpd  (%r8,%rcx,8), %ymm1, %ymm2
    vmulpd  32(%r8,%rcx,8), %ymm1, %ymm3
    vmulpd  64(%r8,%rcx,8), %ymm1, %ymm4
    vmulpd  96(%r8,%rcx,8), %ymm1, %ymm5
    vaddpd  (%rdi,%rcx,8), %ymm2, %ymm2
    vaddpd  32(%rdi,%rcx,8), %ymm3, %ymm3
    vaddpd  64(%rdi,%rcx,8), %ymm4, %ymm4
    vaddpd  96(%rdi,%rcx,8), %ymm5, %ymm5
    vmovupd %ymm2, (%rdi,%rcx,8)
    vmovupd %ymm3, 32(%rdi,%rcx,8)
    vmovupd %ymm4, 64(%rdi,%rcx,8)
    vmovupd %ymm5, 96(%rdi,%rcx,8)
    mov     %rbp, %rcx
    jmp     .Lj16\@
.Lj4\@:
    lea     4(%rcx), %rbp
    cmp     %r11, %rbp
    jg      .Lj1\@
    vmulpd  (%r8,%rcx,8), %ymm1, %ymm2
    vaddpd  (%rdi,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    mov     %rbp, %rcx
    jmp     .Lj4\@
.Lj1\@:
    cmp     %r11, %rcx
    jge     .Ljd\@
    vmulsd  (%r8,%rcx,8), %xmm1, %xmm2
    vaddsd  (%rdi,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lj1\@
.Ljd\@:
    add     %r9, %r8
    inc     %rbx
    cmp     %r12, %rbx
    jl      .Lk\@
    add     %r9, %rdi
    add     %rdx, %rsi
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
    mov     %rdi, 0(%rsp)           # ni
    mov     %rsi, 8(%rsp)           # nj
    mov     %rdx, 16(%rsp)          # nk
    mov     %rcx, 24(%rsp)          # nl
    mov     %r8, 32(%rsp)           # nm
    mov     %r9, 40(%rsp)           # E
    # stack args: A=104, B=112, F=120, C=128, D=136, G=144

    # E = A * B : M=ni, N=nj, K=nk
    mov     0(%rsp), %r10
    mov     8(%rsp), %r11
    mov     16(%rsp), %r12
    mov     40(%rsp), %r13
    mov     104(%rsp), %r14
    mov     112(%rsp), %r15
    MATMUL

    # F = C * D : M=nj, N=nl, K=nm
    mov     8(%rsp), %r10
    mov     24(%rsp), %r11
    mov     32(%rsp), %r12
    mov     120(%rsp), %r13
    mov     128(%rsp), %r14
    mov     136(%rsp), %r15
    MATMUL

    # G = E * F : M=ni, N=nl, K=nj
    mov     0(%rsp), %r10
    mov     24(%rsp), %r11
    mov     8(%rsp), %r12
    mov     144(%rsp), %r13
    mov     40(%rsp), %r14
    mov     120(%rsp), %r15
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
