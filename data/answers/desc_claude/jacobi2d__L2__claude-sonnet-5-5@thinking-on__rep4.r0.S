    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP S, D
    lea     (\S,%r8), %r9          # center row (i=1)
    mov     \S, %r13               # row above
    lea     (%r9,%r8), %r14        # row below
    lea     (\D,%r8), %r10         # dest row
    mov     $1, %r11
1:  # row loop
    mov     $1, %rax
2:  # vector loop
    cmp     %rbx, %rax
    jg      3f
    vmovupd (%r9,%rax,8), %ymm0
    vaddpd  -8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    add     $4, %rax
    jmp     2b
3:  # scalar loop
    cmp     %r12, %rax
    jge     4f
    vmovsd  (%r9,%rax,8), %xmm0
    vaddsd  -8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    jmp     3b
4:
    add     %r8, %r9
    add     %r8, %r10
    add     %r8, %r13
    add     %r8, %r14
    inc     %r11
    cmp     %r12, %r11
    jl      1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    mov     %rsi, %r8
    shl     $3, %r8                # row stride in bytes
    lea     -1(%rsi), %r12         # n-1
    lea     -5(%rsi), %rbx         # n-5
.Ltime:
    test    %rdi, %rdi
    jle     .Ldone
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jmp     .Ltime
.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
