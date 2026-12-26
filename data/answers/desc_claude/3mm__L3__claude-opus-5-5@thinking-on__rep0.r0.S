    .text
    .globl mm3
    .type mm3, @function

# Fixed register usage inside the macro:
#   r8  = M (rows of output)
#   r9  = N (cols of output)
#   r10 = K (inner dimension)
#   r11 = out pointer (advances per row)
#   r12 = X pointer   (advances per row)
#   r13 = Y base pointer
# Computes out[M x N] = X[M x K] * Y[K x N]
.macro MATMUL
    lea     0(,%r9,8), %rsi          # row stride of out / Y in bytes
    lea     0(,%r10,8), %rdi         # row stride of X in bytes
    mov     %r9, %rdx
    and     $-4, %rdx                # vectorizable column count
    xor     %eax, %eax               # i = 0
1:
    cmp     %r8, %rax
    jge     9f
    # zero output row
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx
2:
    cmp     %rdx, %rcx
    jge     3f
    vmovupd %ymm0, (%r11,%rcx,8)
    add     $4, %rcx
    jmp     2b
3:
    cmp     %r9, %rcx
    jge     4f
    vmovsd  %xmm0, (%r11,%rcx,8)
    inc     %rcx
    jmp     3b
4:
    xor     %ebx, %ebx               # k = 0
    mov     %r13, %r14               # Y row pointer
5:
    cmp     %r10, %rbx
    jge     8f
    vbroadcastsd (%r12,%rbx,8), %ymm1
    xor     %ecx, %ecx
6:
    cmp     %rdx, %rcx
    jge     7f
    vmulpd  (%r14,%rcx,8), %ymm1, %ymm2
    vaddpd  (%r11,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    add     $4, %rcx
    jmp     6b
7:
    cmp     %r9, %rcx
    jge     10f
    vmulsd  (%r14,%rcx,8), %xmm1, %xmm2
    vaddsd  (%r11,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rcx,8)
    inc     %rcx
    jmp     7b
10:
    add     %rsi, %r14
    inc     %rbx
    jmp     5b
8:
    add     %rsi, %r11
    add     %rdi, %r12
    inc     %rax
    jmp     1b
9:
.endm

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    # save register arguments
    mov     %rdi, -48(%rbp)          # ni
    mov     %rsi, -56(%rbp)          # nj
    mov     %rdx, -64(%rbp)          # nk
    mov     %rcx, -72(%rbp)          # nl
    mov     %r8,  -80(%rbp)          # nm
    mov     %r9,  -88(%rbp)          # E
    # stack args: A=16(%rbp) B=24 F=32 C=40 D=48 G=56

    # E = A * B   (ni x nj) = (ni x nk)(nk x nj)
    mov     -48(%rbp), %r8
    mov     -56(%rbp), %r9
    mov     -64(%rbp), %r10
    mov     -88(%rbp), %r11
    mov     16(%rbp), %r12
    mov     24(%rbp), %r13
    MATMUL

    # F = C * D   (nj x nl) = (nj x nm)(nm x nl)
    mov     -56(%rbp), %r8
    mov     -72(%rbp), %r9
    mov     -80(%rbp), %r10
    mov     32(%rbp), %r11
    mov     40(%rbp), %r12
    mov     48(%rbp), %r13
    MATMUL

    # G = E * F   (ni x nl) = (ni x nj)(nj x nl)
    mov     -48(%rbp), %r8
    mov     -72(%rbp), %r9
    mov     -56(%rbp), %r10
    mov     56(%rbp), %r11
    mov     -88(%rbp), %r12
    mov     32(%rbp), %r13
    MATMUL

    vzeroupper
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
