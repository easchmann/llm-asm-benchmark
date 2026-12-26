    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    movq    $1, %rax
1:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r8, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    incq    %rax
    jmp     2b
3:
.endm

jacobi1d:
    movq    $0x4008000000000000, %rax
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
    leaq    -1(%rsi), %r8          # n-1
    testq   %rdi, %rdi
    jle     9f
5:
    PASS    %rdx, %rcx             # B from A
    PASS    %rcx, %rdx             # A from B
    decq    %rdi
    jnz     5b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
