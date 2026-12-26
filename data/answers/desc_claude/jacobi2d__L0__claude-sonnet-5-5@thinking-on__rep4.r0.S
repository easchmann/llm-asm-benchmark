    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PASS S, D
    mov     \S, %r10
    add     %r8, %r10
    mov     \D, %r11
    add     %r8, %r11
    lea     -2(%rsi), %r9
1:
    lea     (%r10,%r8), %r12
    mov     %r10, %r13
    sub     %r8, %r13
    mov     $1, %eax
2:
    lea     4(%rax), %r14
    cmp     %rbx, %r14
    jg      3f
    vmovupd (%r10,%rax,8), %ymm0
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    jmp     2b
3:
    cmp     %rbx, %rax
    jge     4f
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     3b
4:
    add     %r8, %r10
    add     %r8, %r11
    dec     %r9
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    vbroadcastsd .LC02(%rip), %ymm5
    mov     %rsi, %r8
    shl     $3, %r8
    lea     -1(%rsi), %rbx
.Ltloop:
    PASS    %rdx, %rcx
    PASS    %rcx, %rdx
    dec     %rdi
    jnz     .Ltloop
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02:
    .quad 0x3FC999999999999A
    .section .note.GNU-stack,"",@progbits
