    .text
    .globl heat3d
    .type heat3d,@function

# Vectorised over k with AVX (4 doubles), scalar tail.
# B = A + 0.125*(sum of 6 neighbours - 6*A)

.macro STEP src, dst
    mov     %rsi, %r10
    sub     $2, %r10                 # i counter
    lea     8(%r9,%r8), %rax         # byte offset of (1,1,1)
.Li\@:
    mov     %rsi, %r11
    sub     $2, %r11                 # j counter
.Lj\@:
    lea     (\src,%rax), %r13
    lea     (\dst,%rax), %r14
    mov     %rsi, %r12
    sub     $2, %r12                 # k count
    cmp     $4, %r12
    jl      .Ls\@
.Lv\@:
    vmovupd (%r13), %ymm0
    vmovupd -8(%r13), %ymm1
    vaddpd  8(%r13), %ymm1, %ymm1
    vaddpd  (%r13,%r8), %ymm1, %ymm1
    vaddpd  (%r13,%r15), %ymm1, %ymm1
    vaddpd  (%r13,%r9), %ymm1, %ymm1
    vaddpd  (%r13,%rbp), %ymm1, %ymm1
    vmulpd  %ymm6, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)
    add     $32, %r13
    add     $32, %r14
    sub     $4, %r12
    cmp     $4, %r12
    jge     .Lv\@
.Ls\@:
    test    %r12, %r12
    jz      .Ld\@
.Lsl\@:
    vmovsd  (%r13), %xmm0
    vmovsd  -8(%r13), %xmm1
    vaddsd  8(%r13), %xmm1, %xmm1
    vaddsd  (%r13,%r8), %xmm1, %xmm1
    vaddsd  (%r13,%r15), %xmm1, %xmm1
    vaddsd  (%r13,%r9), %xmm1, %xmm1
    vaddsd  (%r13,%rbp), %xmm1, %xmm1
    vmulsd  %xmm6, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14)
    add     $8, %r13
    add     $8, %r14
    dec     %r12
    jnz     .Lsl\@
.Ld\@:
    add     %r8, %rax
    dec     %r11
    jnz     .Lj\@
    lea     (%rax,%r8,2), %rax
    dec     %r10
    jnz     .Li\@
.endm

heat3d:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsi, %r8
    shl     $3, %r8                  # row stride bytes
    mov     %r8, %r9
    imul    %rsi, %r9                # plane stride bytes
    mov     %r8, %r15
    neg     %r15
    mov     %r9, %rbp
    neg     %rbp
    mov     $0x4018000000000000, %rax
    vmovq   %rax, %xmm6
    vbroadcastsd %xmm6, %ymm6
    mov     $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7
.Lt:
    STEP    %rdx, %rcx
    STEP    %rcx, %rdx
    dec     %rdi
    jnz     .Lt
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size heat3d,.-heat3d
    .section .note.GNU-stack,"",@progbits
