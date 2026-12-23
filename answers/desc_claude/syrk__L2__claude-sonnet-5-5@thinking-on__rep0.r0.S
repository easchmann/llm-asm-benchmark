    .text
    .globl syrk
    .type syrk, @function
syrk:
    # rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    xor     %r8d, %r8d              # i = 0
    mov     %rcx, %r11              # row i pointer of A
.Li:
    mov     %rcx, %rax              # row j pointer of A
    xor     %r9d, %r9d              # j = 0
.Lj:
    vxorpd  %xmm2, %xmm2, %xmm2
    xor     %r10d, %r10d            # k = 0
.Lk:
    cmp     %rsi, %r10
    jge     .Lkdone
    vmovsd  (%r11,%r10,8), %xmm3
    vmulsd  (%rax,%r10,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %r10
    jmp     .Lk
.Lkdone:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%r9,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r9,8)
    lea     (%rax,%rsi,8), %rax
    inc     %r9
    cmp     %r8, %r9
    jle     .Lj
    lea     (%r11,%rsi,8), %r11
    lea     (%rdx,%rdi,8), %rdx
    inc     %r8
    cmp     %rdi, %r8
    jl      .Li
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
