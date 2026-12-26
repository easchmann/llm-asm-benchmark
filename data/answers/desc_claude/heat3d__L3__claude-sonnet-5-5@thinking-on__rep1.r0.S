    .text
    .globl heat3d
    .type heat3d, @function

# One 3D stencil body: computes one output (scalar) or four (vector).
.macro BODY mov, add, sub, mul, a, b, c, d, h
    \mov    (%rax), \a
    \add    \a, \a, \d
    \mov    (%rax,%r10), \b
    \sub    \d, \b, \b
    \add    (%rax,%r15), \b, \b
    \mul    \h, \b, \b
    \mov    (%rax,%r9), \c
    \sub    \d, \c, \c
    \add    (%rax,%rsi), \c, \c
    \mul    \h, \c, \c
    \add    \c, \b, \b
    \mov    8(%rax), \c
    \sub    \d, \c, \c
    \add    -8(%rax), \c, \c
    \mul    \h, \c, \c
    \add    \c, \b, \b
    \add    \a, \b, \b
    \mov    \b, (%rbx)
.endm

.macro STEP src, dst
    lea     (%r10,%r9), %r13
    lea     -2(%r8), %r11
.Li_\@:
    lea     -2(%r8), %r12
.Lj_\@:
    lea     8(\src,%r13), %rax
    lea     8(\dst,%r13), %rbx
    lea     -2(%r8), %r14
.Lv_\@:
    cmp     $4, %r14
    jb      .Lt_\@
    BODY    vmovupd, vaddpd, vsubpd, vmulpd, %ymm0, %ymm1, %ymm2, %ymm3, %ymm15
    add     $32, %rax
    add     $32, %rbx
    sub     $4, %r14
    jmp     .Lv_\@
.Lt_\@:
    test    %r14, %r14
    jz      .Ld_\@
    BODY    vmovsd, vaddsd, vsubsd, vmulsd, %xmm0, %xmm1, %xmm2, %xmm3, %xmm15
    add     $8, %rax
    add     $8, %rbx
    dec     %r14
    jmp     .Lt_\@
.Ld_\@:
    add     %r9, %r13
    dec     %r12
    jnz     .Lj_\@
    add     %r9, %r13
    add     %r9, %r13
    dec     %r11
    jnz     .Li_\@
.endm

heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsi, %r8
    lea     (,%r8,8), %r9
    mov     %r9, %r10
    imul    %r8, %r10
    mov     %r10, %r15
    neg     %r15
    mov     %r9, %rsi
    neg     %rsi
    mov     $0x3fc0000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
.Lstep:
    STEP    %rdx, %rcx
    STEP    %rcx, %rdx
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
