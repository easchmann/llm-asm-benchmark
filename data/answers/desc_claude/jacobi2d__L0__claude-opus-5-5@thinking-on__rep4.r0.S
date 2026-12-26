    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# rdi = tsteps, rsi = n, rdx = A, rcx = B
# r11 = n*8 (row stride in bytes), r13 = n-1
# r8 = i, r9 = src row ptr, r10 = dst row ptr
# rbx = src row above, r12 = src row below, rax = j

.macro SWEEP src, dst
    mov     $1, %r8
    lea     (\src,%r11), %r9
    lea     (\dst,%r11), %r10
1:
    cmp     %r13, %r8
    jae     9f
    mov     %r9, %rbx
    sub     %r11, %rbx
    lea     (%r9,%r11), %r12
    mov     $1, %eax
2:
    lea     4(%rax), %r14
    cmp     %r13, %r14
    ja      3f
    vmovupd (%r9,%rax,8), %ymm0
    vaddpd  -8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    mov     %r14, %rax
    jmp     2b
3:
    cmp     %r13, %rax
    jae     4f
    vmovsd  (%r9,%rax,8), %xmm0
    vaddsd  -8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    jmp     3b
4:
    add     %r11, %r9
    add     %r11, %r10
    inc     %r8
    jmp     1b
9:
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    vbroadcastsd .Lc02(%rip), %ymm15
    lea     0(,%rsi,8), %r11
    lea     -1(%rsi), %r13

    test    %rdi, %rdi
    jle     .Ldone

.Ltloop:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
