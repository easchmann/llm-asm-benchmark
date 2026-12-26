    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # System V AMD64 ABI:
    #   rdi = n, xmm0 = a, rsi = x, rdx = y
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                # vec_end = n & -4  (largest multiple of 4 <= n)
    je      .Ltail                  # if vec_end == 0 (n = 1,2,3), skip vector path
    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}

.Lvec:                              # do-while loop, floor(n/4) iterations
    vmovupd (%rsi,%rcx,8), %ymm2    # ymm2 = x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2  # ymm2 += y[i..i+3]
    vmovupd %ymm2, (%rdx,%rcx,8)    # y[i..i+3] = ymm2
    addq    $4, %rcx                # i += 4
    cmpq    %r8, %rcx
    jl      .Lvec                   # continue while i < vec_end

.Ltail:                             # pre-tested while loop, (n mod 4) iterations
    cmpq    %rdi, %rcx
    jge     .Ldone                  # skip if i >= n
.Ltail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm2    # xmm2 = x[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2  # xmm2 += y[i]
    vmovsd  %xmm2, (%rdx,%rcx,8)    # y[i] = xmm2
    incq    %rcx                    # i += 1
    cmpq    %rdi, %rcx
    jl      .Ltail_loop             # continue while i < n

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalty in caller
    ret
    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
