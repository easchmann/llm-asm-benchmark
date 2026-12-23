.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rcx
    cmpq    $4, %rcx
    jl      .Ltail

    movq    %rcx, %r8
    andq    $-4, %r8        # largest multiple of 4 <= n

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lloop4

.Ltail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
