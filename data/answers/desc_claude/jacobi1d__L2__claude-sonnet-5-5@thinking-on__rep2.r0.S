    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov     $1, %r10
1:
    lea     4(%r10), %rax
    cmp     %r11, %rax
    ja      2f
    vmovupd -8(\src,%r10,8), %ymm0
    vaddpd  (\src,%r10,8), %ymm0, %ymm0
    vaddpd  8(\src,%r10,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r10,8)
    add     $4, %r10
    jmp     1b
2:
    cmp     %r11, %r10
    jae     3f
    vmovsd  -8(\src,%r10,8), %xmm0
    vaddsd  (\src,%r10,8), %xmm0, %xmm0
    vaddsd  8(\src,%r10,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r10,8)
    inc     %r10
    jmp     2b
3:
.endm

jacobi1d:
    mov     $0x4008000000000000, %rax
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
    lea     -1(%rsi), %r11          # n-1 (exclusive limit)
    mov     %rdx, %r8               # A
    mov     %rcx, %r9               # B
.Lstep:
    PASS    %r8, %r9                # B from A
    PASS    %r9, %r8                # A from B
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
