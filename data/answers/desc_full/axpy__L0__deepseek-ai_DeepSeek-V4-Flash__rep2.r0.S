.globl axpy
axpy:
    # System V: RDI = n, XMM0 = a, RSI = x, RDX = y
    vbroadcastsd %xmm0, %ymm4           # ymm4 = {a, a, a, a}
    xorl %ecx, %ecx                     # i = 0

.Lloop:
    cmpq %rdi, %rcx                     # while (i < n)
    jge .Ldone

    # Check if we still have at least 4 elements to process
    movq %rdi, %r8
    subq %rcx, %r8                      # remaining = n - i
    cmpq $4, %r8
    jl .Lscalar

    # Vector path: 4 doubles at a time
    vmovupd (%rsi,%rcx,8), %ymm0       # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm1       # load y[i..i+3]
    vfmadd231pd %ymm4, %ymm0, %ymm1    # y = a*x + y
    vmovupd %ymm1, (%rdx,%rcx,8)       # store back
    addq $4, %rcx
    jmp .Lloop

.Lscalar:
    # Scalar tail: 1 element at a time
    vmovsd (%rsi,%rcx,8), %xmm0        # x[i]
    vmovsd (%rdx,%rcx,8), %xmm1        # y[i]
    vfmadd231sd %xmm0, %xmm4, %xmm1    # y[i] = a*x[i] + y[i]  (use low part of ymm4)
    vmovsd %xmm1, (%rdx,%rcx,8)
    incq %rcx
    jmp .Lloop

.Ldone:
    vzeroupper
    ret
