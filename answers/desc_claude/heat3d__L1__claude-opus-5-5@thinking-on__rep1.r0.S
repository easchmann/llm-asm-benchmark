    .section .rodata
    .align 8
.Lc0125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function

# One sweep: dst interior <- stencil(src)
# Registers used:
#   r8  = plane stride (n*n*8),  r10 = -r8
#   r9  = row stride   (n*8),    r11 = -r9
#   r14 = n-2
#   ymm15 = broadcast 0.125
.macro SWEEP S, D
    lea     (%r8,%r9), %r13
    add     $8, %r13                 # offset of (1,1,1)
    mov     %r14, %r12               # i counter
.Li\@:
    mov     %r14, %rbx               # j counter
.Lj\@:
    lea     (\S,%r13), %rsi
    lea     (\D,%r13), %rdi
    mov     %r14, %rax               # k counter
.Lv\@:
    cmp     $4, %rax
    jb      .Ls\@
    vmovupd (%rsi), %ymm0            # a
    vaddpd  %ymm0, %ymm0, %ymm1      # 2a
    vmovupd (%rsi,%r8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rsi,%r10), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm3
    vmovupd (%rsi,%r9), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rsi,%r11), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd 8(%rsi), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rsi), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rax
    jmp     .Lv\@
.Ls\@:
    test    %rax, %rax
    jz      .Ld\@
.Ls2\@:
    vmovsd  (%rsi), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%rsi,%r8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rsi,%r10), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm3
    vmovsd  (%rsi,%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rsi,%r11), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  8(%rsi), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%rsi), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rax
    jnz     .Ls2\@
.Ld\@:
    add     %r9, %r13
    dec     %rbx
    jnz     .Lj\@
    lea     (%r13,%r9,2), %r13       # skip to (i+1,1,1)
    dec     %r12
    jnz     .Li\@
.endm

heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15               # tsteps
    lea     -2(%rsi), %r14           # n-2
    lea     0(,%rsi,8), %r9          # row stride bytes
    mov     %r9, %r8
    imul    %rsi, %r8                # plane stride bytes
    mov     %r8, %r10
    neg     %r10
    mov     %r9, %r11
    neg     %r11
    vbroadcastsd .Lc0125(%rip), %ymm15

.Lt:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    dec     %r15
    jnz     .Lt

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
