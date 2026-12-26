    .text
    .globl jacobi1d
    .type jacobi1d, @function

# rdi = tsteps, rsi = n, rdx = A, rcx = B
.macro PASS src, dst
    mov     $1, %r8
    lea     4(%r8), %rax
    cmp     %r9, %rax
    jg      2f
1:
    vmovupd -8(\src,%r8,8), %ymm0
    vaddpd  (\src,%r8,8), %ymm0, %ymm0
    vaddpd  8(\src,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    add     $4, %r8
    lea     4(%r8), %rax
    cmp     %r9, %rax
    jle     1b
2:
    cmp     %r9, %r8
    jge     4f
3:
    vmovsd  -8(\src,%r8,8), %xmm0
    vaddsd  (\src,%r8,8), %xmm0, %xmm0
    vaddsd  8(\src,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r8,8)
    inc     %r8
    cmp     %r9, %r8
    jl      3b
4:
.endm

jacobi1d:
    mov     $0x4008000000000000, %rax
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
    lea     -1(%rsi), %r9
    test    %rdi, %rdi
    jle     9f
8:
    PASS    %rdx, %rcx
    PASS    %rcx, %rdx
    dec     %rdi
    jnz     8b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
