.globl axpy
.type axpy,@function

axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y
    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # ymm1 = {a,a,a,a}
    xor     %rcx, %rcx             # rcx = index

    mov     %rdi, %r8
    and     $-4, %r8               # r8 = n rounded down to multiple of 4

    cmp     %r8, %rcx
    jge     .Lrem

.Lmain:
    vmovupd (%rsi,%rcx,8), %ymm2   # ymm2 = x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2    # ymm2 = a * x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm3   # ymm3 = y[i..i+3]
    vaddpd  %ymm3, %ymm2, %ymm2    # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx,%rcx,8)   # store result
    add     $4, %rcx
    cmp     %r8, %rcx
    jl      .Lmain

.Lrem:
    cmp     %rdi, %rcx
    jge     .Ldone

.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
