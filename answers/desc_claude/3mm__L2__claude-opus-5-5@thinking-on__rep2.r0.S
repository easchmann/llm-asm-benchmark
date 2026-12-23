    .text
    .globl  mm3
    .type   mm3, @function

# MATMUL computes X = Y * Z.
#   X is m x n, Y is m x p, Z is p x n, all row-major.
# Inputs:
#   r10 = m, r11 = n, r12 = p
#   r13 = X, r14 = Y, r15 = Z
# Clobbers: rax, rbx, rcx, rdx, rsi, rdi, rbp, r8, r9, ymm0-ymm2
    .macro MATMUL
    mov     %r13, %rdi              # X row pointer
    mov     %r14, %rsi              # Y row pointer
    lea     (,%r11,8), %r9          # n*8 = row stride of X and Z
    lea     (,%r12,8), %rcx         # p*8 = row stride of Y
    xor     %eax, %eax              # i = 0
1:
    # Zero row i of X.
    xor     %r8d, %r8d
    vxorpd  %ymm2, %ymm2, %ymm2
2:
    lea     4(%r8), %rbp
    cmp     %r11, %rbp
    ja      3f
    vmovupd %ymm2, (%rdi,%r8,8)
    mov     %rbp, %r8
    jmp     2b
3:
    cmp     %r11, %r8
    jae     4f
    movq    $0, (%rdi,%r8,8)
    inc     %r8
    jmp     3b
4:
    mov     %r15, %rdx              # Z row pointer
    xor     %ebx, %ebx              # k = 0
5:
    vbroadcastsd (%rsi,%rbx,8), %ymm0   # Y[i][k]
    xor     %r8d, %r8d              # j = 0
6:
    lea     4(%r8), %rbp
    cmp     %r11, %rbp
    ja      7f
    vmulpd  (%rdx,%r8,8), %ymm0, %ymm1
    vaddpd  (%rdi,%r8,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%r8,8)
    mov     %rbp, %r8
    jmp     6b
7:
    cmp     %r11, %r8
    jae     8f
    vmulsd  (%rdx,%r8,8), %xmm0, %xmm1
    vaddsd  (%rdi,%r8,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r8,8)
    inc     %r8
    jmp     7b
8:
    add     %r9, %rdx
    inc     %rbx
    cmp     %r12, %rbx
    jb      5b

    add     %r9, %rdi
    add     %rcx, %rsi
    inc     %rax
    cmp     %r10, %rax
    jb      1b
    .endm

mm3:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp
    # Saved arguments
    mov     %rdi, 0(%rsp)           # ni
    mov     %rsi, 8(%rsp)           # nj
    mov     %rdx, 16(%rsp)          # nk
    mov     %rcx, 24(%rsp)          # nl
    mov     %r8, 32(%rsp)           # nm
    mov     %r9, 40(%rsp)           # E
    # Stack arguments: A=104, B=112, F=120, C=128, D=136, G=144

    # Step 1: E = A * B   (ni x nk) * (nk x nj)
    mov     0(%rsp), %r10
    mov     8(%rsp), %r11
    mov     16(%rsp), %r12
    mov     40(%rsp), %r13
    mov     104(%rsp), %r14
    mov     112(%rsp), %r15
    MATMUL

    # Step 2: F = C * D   (nj x nm) * (nm x nl)
    mov     8(%rsp), %r10
    mov     24(%rsp), %r11
    mov     32(%rsp), %r12
    mov     120(%rsp), %r13
    mov     128(%rsp), %r14
    mov     136(%rsp), %r15
    MATMUL

    # Step 3: G = E * F   (ni x nj) * (nj x nl)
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
    pop     %rbx
    pop     %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
