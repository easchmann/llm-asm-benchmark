    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro SWEEP src, dst
    movq    $1, %r8
    leaq    -1(%rsi), %r9
1:
    leaq    4(%r8), %rax
    cmpq    %r9, %rax
    jg      2f
    vmovupd -8(\src,%r8,8), %ymm0
    vaddpd  (\src,%r8,8), %ymm0, %ymm0
    vaddpd  8(\src,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    addq    $4, %r8
    jmp     1b
2:
    cmpq    %r9, %r8
    jge     3f
    vmovsd  -8(\src,%r8,8), %xmm0
    vaddsd  (\src,%r8,8), %xmm0, %xmm0
    vaddsd  8(\src,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r8,8)
    incq    %r8
    jmp     2b
3:
.endm

jacobi1d:
    movq    $0x4008000000000000, %rax
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
    movq    %rdi, %r10
    testq   %r10, %r10
    jle     9f
8:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    decq    %r10
    jnz     8b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
