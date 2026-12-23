    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1   # ymm1 = {a,a,a,a}
    xorq    %rcx, %rcx          # rcx = index

    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n rounded down to multiple of 4
    cmpq    $4, %rdi
    jl      .Lscalar_loop

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lscalar_body:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_body

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
