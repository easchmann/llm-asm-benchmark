.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (double *)
    # xmm0 = a (double)

    movq    %rdi, %rax           # rax = n
    andq    $-4, %rax            # rax = n & -4 (end index for vector loop)
    xorq    %rcx, %rcx           # rcx = i = 0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a, a, a, a]

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lsca_loop           # if i >= n_vec_end, goto scalar loop

    vmovupd (%rsi,%rcx,8), %ymm1     # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)     # store y[i..i+3]

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lsca_loop:
    cmpq    %rdi, %rcx
    jge     .Lend                # if i >= n, done

    vmovsd  (%rsi,%rcx,8), %xmm1     # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1      # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)     # store y[i]

    incq    %rcx
    jmp     .Lsca_loop

.Lend:
    vzeroupper
    ret
.size axpy, .-axpy
