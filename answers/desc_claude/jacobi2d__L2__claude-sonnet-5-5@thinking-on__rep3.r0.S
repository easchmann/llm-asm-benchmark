    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .macro SWEEP src, dst
    lea     -2(%rsi), %r9            # rows remaining = n-2
    lea     (%r8,%\src), %r10        # row i of src
    mov     %\src, %r15              # row i-1
    lea     (%r10,%r8), %r14         # row i+1
    lea     (%r8,%\dst), %r11        # row i of dst
1:
    mov     $1, %eax
2:
    lea     4(%rax), %rbx
    cmp     %r13, %rbx
    jg      3f
    vmovupd (%r10,%rax,8), %ymm0
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0
    vaddpd  (%r15,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    jmp     2b
3:
    cmp     %r13, %rax
    jge     4f
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     3b
4:
    add     %r8, %r10
    add     %r8, %r11
    add     %r8, %r14
    add     %r8, %r15
    dec     %r9
    jnz     1b
    .endm

jacobi2d:
    push    %rbx
    push    %r13
    push    %r14
    push    %r15
    vbroadcastsd .LC02(%rip), %ymm1
    lea     -1(%rsi), %r13           # n-1
    lea     (,%rsi,8), %r8           # row stride in bytes
0:
    SWEEP   rdx, rcx
    SWEEP   rcx, rdx
    dec     %rdi
    jnz     0b
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
