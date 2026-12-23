    .text
    .globl heat3d
    .type heat3d, @function

# one sweep: src -> dst
.macro SWEEP S, D
    mov     \S, %r12
    add     %r9, %r12
    mov     \D, %r13
    add     %r9, %r13
    mov     %r8, %r10
    shr     $3, %r10
    sub     $2, %r10
    mov     %r10, 8(%rsp)
.Li\@:
    lea     (%r12,%r8), %r14
    lea     (%r13,%r8), %r15
    mov     %r8, %r11
    shr     $3, %r11
    sub     $2, %r11
.Lj\@:
    lea     (%r14,%r8), %rax
    mov     %r14, %rbp
    sub     %r8, %rbp
    lea     (%r14,%r9), %rdi
    mov     %r14, %rsi
    sub     %r9, %rsi
    mov     $8, %ebx
    lea     -40(%r8), %r10
.Lv\@:
    cmp     %r10, %rbx
    jg      .Lvd\@
    vmovupd (%r14,%rbx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm1
    vmovupd (%rdi,%rbx), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rsi,%rbx), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vmovupd (%rax,%rbx), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rbp,%rbx), %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd 8(%r14,%rbx), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r14,%rbx), %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rbx)
    add     $32, %rbx
    jmp     .Lv\@
.Lvd\@:
.Ls\@:
    cmp     16(%rsp), %rbx
    jge     .Lsd\@
    vmovsd  (%r14,%rbx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1
    vmovsd  (%rdi,%rbx), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rsi,%rbx), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  (%rax,%rbx), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rbp,%rbx), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%r14,%rbx), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r14,%rbx), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rbx)
    add     $8, %rbx
    jmp     .Ls\@
.Lsd\@:
    add     %r8, %r14
    add     %r8, %r15
    dec     %r11
    jnz     .Lj\@
    add     %r9, %r12
    add     %r9, %r13
    decq    8(%rsp)
    jnz     .Li\@
.endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp
    mov     %rdi, (%rsp)
    lea     (,%rsi,8), %r8
    mov     %rsi, %r9
    imul    %rsi, %r9
    shl     $3, %r9
    lea     -8(%r8), %rax
    mov     %rax, 16(%rsp)
    vbroadcastsd .Lc125(%rip), %ymm14
    vbroadcastsd .Lc2(%rip), %ymm15
.Lt:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    decq    (%rsp)
    jnz     .Lt
    vzeroupper
    add     $24, %rsp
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
.Lc125: .double 0.125
.Lc2:   .double 2.0

    .section .note.GNU-stack,"",@progbits
