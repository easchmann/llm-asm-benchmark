.globl axpy
.text
.p2align 4
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx
    xorq    %rax, %rax

    cmpq    $4, %rcx
    jl      .Ltail_setup

    movq    %rcx, %r8
    andq    $-4, %r8          # r8 = n rounded down to multiple of 4

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd213pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvec_loop

.Ltail_setup:
    cmpq    %rcx, %rax
    jge     .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd213sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret
