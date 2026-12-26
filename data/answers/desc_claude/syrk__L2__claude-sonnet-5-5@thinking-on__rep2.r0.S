    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    movq    %rsi, %r12
    andq    $-4, %r12            # m rounded down to multiple of 4
    xorq    %r8, %r8             # i = 0
.Li:
    movq    %r8, %r11
    imulq   %rsi, %r11
    leaq    (%rcx,%r11,8), %r11  # &A[i*m]
    movq    %r8, %r10
    imulq   %rdi, %r10
    leaq    (%rdx,%r10,8), %r10  # &C[i*n]
    xorq    %r9, %r9             # j = 0
    movq    %rcx, %rax           # &A[j*m]
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rbx, %rbx
    cmpq    %r12, %rbx
    jge     .Lred
.Lvec:
    vmovupd (%r11,%rbx,8), %ymm3
    vmulpd  (%rax,%rbx,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lvec
.Lred:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    cmpq    %rsi, %rbx
    jge     .Ldone
.Ltail:
    vmovsd  (%r11,%rbx,8), %xmm3
    vmulsd  (%rax,%rbx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Ltail
.Ldone:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r9,8)
    leaq    (%rax,%rsi,8), %rax
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
