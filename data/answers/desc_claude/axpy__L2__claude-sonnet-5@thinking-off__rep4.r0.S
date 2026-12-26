.globl axpy
.type axpy,@function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # broadcast a into low128 (2 doubles)
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # broadcast a into full ymm0 (4 doubles)

    movq    %rdi, %rcx
    xorq    %rax, %rax           # index

    # process 4 doubles at a time
    movq    %rcx, %r8
    shrq    $2, %r8              # r8 = n/4
    testq   %r8, %r8
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1      # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2      # y[i..i+3]
    vfmadd213pd %ymm2, %ymm0, %ymm1   # ymm1 = ymm0*ymm1 + ymm2
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    decq    %r8
    jnz     .Lvec_loop

.Ltail:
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

.size axpy, .-axpy
