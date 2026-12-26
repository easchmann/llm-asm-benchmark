    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov     $1, %rax
    lea     -1(%rsi), %r8
1:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm1
    vaddpd  (\src,%rax,8), %ymm1, %ymm1
    vaddpd  8(\src,%rax,8), %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%rax,8)
    add     $4, %rax
    jmp     1b
2:
    cmp     %r8, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm1
    vaddsd  (\src,%rax,8), %xmm1, %xmm1
    vaddsd  8(\src,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%rax,8)
    inc     %rax
    jmp     2b
3:
.endm

jacobi1d:
    test    %rdi, %rdi
    jle     9f
    vbroadcastsd .Lc(%rip), %ymm0
8:
    PASS    %rdx, %rcx
    PASS    %rcx, %rdx
    dec     %rdi
    jnz     8b
9:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lc:
    .quad 0x3FD5555555555555

    .section .note.GNU-stack,"",@progbits
