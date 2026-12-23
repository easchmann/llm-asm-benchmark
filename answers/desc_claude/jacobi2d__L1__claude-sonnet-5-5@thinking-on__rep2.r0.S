    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP src, dst
    lea     (\src,%r8), %r10
    add     $8, %r10
    lea     (\dst,%r8), %r11
    add     $8, %r11
    lea     -2(%rsi), %r9
1:
    xor     %eax, %eax
    lea     -2(%rsi), %r12
2:
    cmp     $4, %r12
    jl      3f
    vmovupd (%r10,%rax,8), %ymm1
    vaddpd  -8(%r10,%rax,8), %ymm1, %ymm1
    vaddpd  8(%r10,%rax,8), %ymm1, %ymm1
    vaddpd  (%r10,%r8), %ymm1, %ymm1
    vaddpd  (%r10,%r13), %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rax,8)
    add     $4, %rax
    sub     $4, %r12
    jmp     2b
3:
    test    %r12, %r12
    jz      4f
    vmovsd  (%r10,%rax,8), %xmm1
    vaddsd  -8(%r10,%rax,8), %xmm1, %xmm1
    vaddsd  8(%r10,%rax,8), %xmm1, %xmm1
    vaddsd  (%r10,%r8), %xmm1, %xmm1
    vaddsd  (%r10,%r13), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rax,8)
    inc     %rax
    dec     %r12
    jmp     3b
4:
    add     %r8, %r10
    add     %r8, %r11
    dec     %r9
    jnz     1b
.endm

jacobi2d:
    push    %r12
    push    %r13
    mov     %rsi, %r8
    shl     $3, %r8
    mov     %r8, %r13
    neg     %r13
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0
5:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    dec     %rdi
    jnz     5b
    vzeroupper
    pop     %r13
    pop     %r12
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
