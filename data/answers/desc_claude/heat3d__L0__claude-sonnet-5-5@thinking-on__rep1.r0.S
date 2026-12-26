    .text
    .globl heat3d
    .type heat3d, @function

.macro PASS id, src, dst
    mov     \src, %r8
    lea     8(%r10,%r11), %rax
    add     %rax, %r8
    mov     \dst, %r15
    sub     \src, %r15
    mov     %rbp, %r9
.Li\id:
    mov     %rbp, %r12
.Lj\id:
    xor     %eax, %eax
.Lv\id:
    lea     4(%rax), %rbx
    cmp     %rbp, %rbx
    ja      .Ls\id
    lea     (%r8,%rax,8), %rbx
    vmovupd (%rbx), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm1
    vmovupd (%rbx,%r11), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r14), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%rbx,%r10), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rbx,%r13), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd 8(%rbx), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rbx), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%r15)
    add     $4, %rax
    jmp     .Lv\id
.Ls\id:
    cmp     %rbp, %rax
    jae     .Ljd\id
    lea     (%r8,%rax,8), %rbx
    vmovsd  (%rbx), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm1
    vmovsd  (%rbx,%r11), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r14), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%rbx,%r10), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rbx,%r13), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  8(%rbx), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rbx), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r15)
    inc     %rax
    jmp     .Ls\id
.Ljd\id:
    add     %r10, %r8
    dec     %r12
    jnz     .Lj\id
    add     %r10, %r8
    add     %r10, %r8
    dec     %r9
    jnz     .Li\id
.endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    vbroadcastsd .Lc_eighth(%rip), %ymm15
    vbroadcastsd .Lc_two(%rip), %ymm14
    lea     (,%rsi,8), %r10
    mov     %r10, %r11
    imul    %rsi, %r11
    mov     %r10, %r13
    neg     %r13
    mov     %r11, %r14
    neg     %r14
    lea     -2(%rsi), %rbp
.Lt:
    PASS 1, %rdx, %rcx
    PASS 2, %rcx, %rdx
    dec     %rdi
    jnz     .Lt
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc_eighth:
    .double 0.125
.Lc_two:
    .double 2.0
    .section .note.GNU-stack,"",@progbits
