    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PHASE src, dst
    lea     (\src,%r10), %r8        # src row i (i=1)
    mov     \src, %rbx              # src row i-1
    lea     (%r8,%r10), %r12        # src row i+1
    lea     (\dst,%r10), %rax       # dst row i
    lea     -2(%rsi), %r14          # rows remaining
1:                                  # row loop
    mov     $1, %r9
2:                                  # vector loop
    lea     4(%r9), %r11
    cmp     %r13, %r11
    jg      3f
    vmovupd (%r8,%r9,8), %ymm0
    vaddpd  -8(%r8,%r9,8), %ymm0, %ymm0
    vaddpd  8(%r8,%r9,8), %ymm0, %ymm0
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r9,8)
    add     $4, %r9
    jmp     2b
3:                                  # scalar tail
    cmp     %r13, %r9
    jge     4f
    vmovsd  (%r8,%r9,8), %xmm0
    vaddsd  -8(%r8,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r8,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r9,8)
    inc     %r9
    jmp     3b
4:
    add     %r10, %r8
    add     %r10, %rbx
    add     %r10, %r12
    add     %r10, %rax
    dec     %r14
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    mov     %rsi, %r10
    shl     $3, %r10                # row stride in bytes
    lea     -1(%rsi), %r13          # n-1
    mov     $0x3FC999999999999A, %r11
    vmovq   %r11, %xmm5
    vbroadcastsd %xmm5, %ymm5
5:
    PHASE   %rdx, %rcx              # B from A
    PHASE   %rcx, %rdx              # A from B
    dec     %rdi
    jnz     5b
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
