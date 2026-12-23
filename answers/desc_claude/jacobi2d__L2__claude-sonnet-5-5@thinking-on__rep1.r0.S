    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP src, dst
    lea     8(\src,%r8), %r12
    lea     8(\dst,%r8), %r13
    mov     %rsi, %r9
    dec     %r9
1:  # row loop
    mov     %r12, %r10
    mov     %r13, %r11
    mov     %rsi, %rax
    dec     %rax
2:  # vector loop
    cmp     $4, %rax
    jb      3f
    vmovupd (%r10), %ymm0
    vaddpd  -8(%r10), %ymm0, %ymm0
    vaddpd  8(%r10), %ymm0, %ymm0
    vaddpd  (%r10,%r8), %ymm0, %ymm0
    vaddpd  (%r10,%rbx), %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add     $32, %r10
    add     $32, %r11
    sub     $4, %rax
    jmp     2b
3:  # scalar tail
    test    %rax, %rax
    jz      4f
    vmovsd  (%r10), %xmm0
    vaddsd  -8(%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vaddsd  (%r10,%r8), %xmm0, %xmm0
    vaddsd  (%r10,%rbx), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jmp     3b
4:
    add     %r8, %r12
    add     %r8, %r13
    dec     %r9
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    mov     %rsi, %r8
    shl     $3, %r8
    mov     %r8, %rbx
    neg     %rbx
    dec     %rsi            # rsi = n-1
    vbroadcastsd .LC02(%rip), %ymm5
.Lstep:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
