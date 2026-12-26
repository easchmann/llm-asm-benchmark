.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # rcx = element index i
    # rax = n rounded down to multiple of 4 (vector loop limit)
    # ymm0 = broadcast a
    # ymm1 = temporary vector register

    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4 (round down to multiple of 4)
    xorq    %rcx, %rcx            # rcx = i = 0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

.Lvec_loop:
    cmpq    %rax, %rcx            # if i >= n_vec_end, exit vector loop
    jge     .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1  # load x[i..i+3] (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)  # store y[i..i+3] (unaligned)

    addq    $4, %rcx              # i += 4
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx            # if i >= n, exit scalar loop
    jge     .Lend

    vmovsd  (%rsi,%rcx,8), %xmm1  # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = a * x[i]
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)  # store y[i]

    incq    %rcx                  # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                    # clear upper ymm state for legacy SSE compatibility
    ret

.size axpy, .-axpy
