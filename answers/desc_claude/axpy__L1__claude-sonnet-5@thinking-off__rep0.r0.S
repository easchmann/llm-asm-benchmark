.globl axpy
.p2align 4
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax
    movq    %rdi, %rcx
    andq    $-4, %rcx           # rcx = n rounded down to multiple of 4
    testq   %rcx, %rcx
    jz      .Ltail_setup

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd213pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail_setup:
    cmpq    %rdi, %rax
    jge     .Ldone

.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd213sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail

.Ldone:
    vzeroupper
    ret
