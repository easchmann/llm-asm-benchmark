    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP src, dst
    mov     %rsi, %r10
    shl     $3, %r10                # stride in bytes
    lea     (\src,%r10), %r8        # src row 1
    lea     (\dst,%r10), %r9        # dst row 1
    lea     (%r8,%r10), %r12        # src row 2 (below)
    mov     \src, %r13              # src row 0 (above)
    lea     -2(%rsi), %rax          # rows remaining
    lea     -4(%rsi), %rbx          # vector limit
    lea     -1(%rsi), %r14          # scalar limit (exclusive)
1:  # row loop
    mov     $1, %r11
2:  # vector loop
    cmp     %rbx, %r11
    jge     3f
    vmovupd (%r8,%r11,8), %ymm0
    vaddpd  -8(%r8,%r11,8), %ymm0, %ymm0
    vaddpd  8(%r8,%r11,8), %ymm0, %ymm0
    vaddpd  (%r12,%r11,8), %ymm0, %ymm0
    vaddpd  (%r13,%r11,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r11,8)
    add     $4, %r11
    jmp     2b
3:  # scalar loop
    cmp     %r14, %r11
    jge     4f
    vmovsd  (%r8,%r11,8), %xmm0
    vaddsd  -8(%r8,%r11,8), %xmm0, %xmm0
    vaddsd  8(%r8,%r11,8), %xmm0, %xmm0
    vaddsd  (%r12,%r11,8), %xmm0, %xmm0
    vaddsd  (%r13,%r11,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r11,8)
    inc     %r11
    jmp     3b
4:
    add     %r10, %r8
    add     %r10, %r9
    add     %r10, %r12
    add     %r10, %r13
    dec     %rax
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    vbroadcastsd .Lc02(%rip), %ymm15
.Lstep:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .quad 0x3FC999999999999A
    .section .note.GNU-stack,"",@progbits
