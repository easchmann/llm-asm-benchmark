    .text
    .globl heat3d
    .type heat3d, @function

.macro PASS S, D
    lea     (r8_dummy_unused), %rax
.endm

.macro HPASS S, D
    lea     (%r8,%r9), %r15
    add     $8, %r15
    mov     %rsi, %r10
.Li\@:
    mov     %r15, %r13
    mov     %rsi, %r11
.Lj\@:
    lea     (\S,%r13), %rax
    lea     (\D,%r13), %r14
    mov     %rsi, %r12
.Lv\@:
    cmp     $4, %r12
    jb      .Lt\@
    vmovupd (%rax), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm1
    vmovupd (%rax,%r9), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%rbp), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%rax,%r8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rax,%rbx), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd 8(%rax), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    add     $32, %rax
    add     $32, %r14
    sub     $4, %r12
    jmp     .Lv\@
.Lt\@:
    test    %r12, %r12
    jz      .Ld\@
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm1
    vmovsd  (%rax,%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%rbp), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%rax,%r8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rax,%rbx), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)
    add     $8, %rax
    add     $8, %r14
    dec     %r12
    jmp     .Lt\@
.Ld\@:
    add     %r8, %r13
    dec     %r11
    jnz     .Lj\@
    add     %r9, %r15
    dec     %r10
    jnz     .Li\@
.endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     $0x3fc0000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    mov     $0x4000000000000000, %rax
    vmovq   %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14
    mov     %rsi, %r8
    shl     $3, %r8
    mov     %r8, %r9
    imul    %rsi, %r9
    mov     %r8, %rbx
    neg     %rbx
    mov     %r9, %rbp
    neg     %rbp
    sub     $2, %rsi
.Lstep:
    HPASS   %rdx, %rcx
    HPASS   %rcx, %rdx
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
