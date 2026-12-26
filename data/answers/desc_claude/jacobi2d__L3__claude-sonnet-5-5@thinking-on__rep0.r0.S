    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PASS src, dst
    mov     \src, %rbx
    lea     (%rbx,%r10), %r8
    lea     (%r8,%r10), %r12
    mov     \dst, %r9
    add     %r10, %r9
    lea     -2(%rsi), %r11
1:
    mov     $1, %rax
2:
    lea     4(%rax), %r13
    cmp     %rsi, %r13
    jge     3f
    vmovupd (%r8,%rax,8), %ymm0
    vaddpd  -8(%r8,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r8,%rax,8), %ymm0, %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax
    jmp     2b
3:
    lea     -1(%rsi), %r13
4:
    cmp     %r13, %rax
    jge     5f
    vmovsd  (%r8,%rax,8), %xmm0
    vaddsd  -8(%r8,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r8,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %rax
    jmp     4b
5:
    add     %r10, %rbx
    add     %r10, %r8
    add     %r10, %r12
    add     %r10, %r9
    dec     %r11
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    mov     %rsi, %r10
    shl     $3, %r10
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7
6:
    PASS    %rdx, %rcx
    PASS    %rcx, %rdx
    dec     %rdi
    jnz     6b
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
