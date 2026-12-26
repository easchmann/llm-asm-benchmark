    .text
    .globl jacobi1d
    .type jacobi1d, @function

.macro PASS src, dst
    mov     $1, %rax
1:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    add     $4, %rax
    jmp     1b
2:
    cmp     %r8, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    inc     %rax
    jmp     2b
3:
.endm

jacobi1d:
    test    %rdi, %rdi
    jle     .Ldone
    lea     -1(%rsi), %r8          # n-1
    vbroadcastsd .Lthree(%rip), %ymm3
.Louter:
    PASS    %rdx, %rcx             # B from A
    PASS    %rcx, %rdx             # A from B
    dec     %rdi
    jnz     .Louter
    vzeroupper
.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
