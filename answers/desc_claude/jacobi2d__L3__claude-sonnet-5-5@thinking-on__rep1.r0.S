    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP src, dst
    mov     $1, %r10                 # i
1:
    mov     %r10, %r11
    imul    %r9, %r11                # i*stride
    lea     (\src,%r11), %r8         # center row
    lea     (\dst,%r11), %rax        # dest row
    mov     %r8, %rbp
    sub     %r9, %rbp                # up row
    lea     (%r8,%r9), %r12          # down row
    mov     $1, %r11                 # j
2:  # vector loop: while j+4 <= n-1
    lea     4(%r11), %r13
    cmp     %rbx, %r13
    jg      3f
    vmovupd (%r8,%r11,8), %ymm0
    vaddpd  -8(%r8,%r11,8), %ymm0, %ymm0
    vaddpd  8(%r8,%r11,8), %ymm0, %ymm0
    vaddpd  (%r12,%r11,8), %ymm0, %ymm0
    vaddpd  (%rbp,%r11,8), %ymm0, %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r11,8)
    add     $4, %r11
    jmp     2b
3:  # scalar tail
    cmp     %rbx, %r11
    jge     4f
    vmovsd  (%r8,%r11,8), %xmm0
    vaddsd  -8(%r8,%r11,8), %xmm0, %xmm0
    vaddsd  8(%r8,%r11,8), %xmm0, %xmm0
    vaddsd  (%r12,%r11,8), %xmm0, %xmm0
    vaddsd  (%rbp,%r11,8), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r11,8)
    inc     %r11
    jmp     3b
4:
    inc     %r10
    cmp     %rbx, %r10
    jl      1b
.endm

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1
    lea     -1(%rsi), %rbx           # n-1
    lea     (,%rsi,8), %r9           # stride in bytes
.Lstep:
    test    %rdi, %rdi
    jle     .Ldone
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jmp     .Lstep
.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
