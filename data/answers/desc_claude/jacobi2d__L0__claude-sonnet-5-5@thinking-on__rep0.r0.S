    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PASS src, dst
    lea  (\src,%r11), %r9
    lea  (\dst,%r11), %r10
    lea  -2(%rsi), %r12
1:
    lea  (%r9,%r11), %rbx
    mov  %r9, %r14
    sub  %r11, %r14
    mov  $1, %eax
2:
    cmp  %r13, %rax
    jge  3f
    vmovupd (%r9,%rax,8), %ymm0
    vaddpd -8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd 8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd (%rbx,%rax,8), %ymm0, %ymm0
    vaddpd (%r14,%rax,8), %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    add  $4, %rax
    jmp  2b
3:
    cmp  %r8, %rax
    jge  4f
    vmovsd (%r9,%rax,8), %xmm0
    vaddsd -8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd (%rbx,%rax,8), %xmm0, %xmm0
    vaddsd (%r14,%rax,8), %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)
    inc  %rax
    jmp  3b
4:
    add  %r11, %r9
    add  %r11, %r10
    dec  %r12
    jnz  1b
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov  $0x3FC999999999999A, %rax
    vmovq %rax, %xmm5
    vbroadcastsd %xmm5, %ymm5
    lea  -1(%rsi), %r8          # n-1
    lea  -4(%rsi), %r13         # n-4
    mov  %rsi, %r11
    shl  $3, %r11               # n*8
5:
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    dec  %rdi
    jnz  5b
    vzeroupper
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
