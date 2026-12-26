    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov     $1, %rax
    lea     -1(%rsi), %r8
1\@:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      2\@f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    add     $4, %rax
    jmp     1\@b
2\@:
    cmp     %r8, %rax
    jge     3\@f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    inc     %rax
    jmp     2\@b
3\@:
.endm

jacobi1d:
    mov     $0x4008000000000000, %rax
    vmovq   %rax, %xmm3
    vbroadcastsd %xmm3, %ymm3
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
