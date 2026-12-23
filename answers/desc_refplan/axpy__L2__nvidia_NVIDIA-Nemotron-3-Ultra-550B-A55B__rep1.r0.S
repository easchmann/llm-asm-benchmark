.section .text
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (double *)
    # xmm0 = a (double)

    # rcx = element index i
    # rax = n rounded down to multiple of 4 (end of vector loop)
    # ymm0 = broadcast(a) for vector multiply
    # xmm0 = a (low lane of ymm0) for scalar multiply
    # ymm1 = temporary vector register

    xorq    %rcx, %rcx            # i = 0
    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4 (multiple of 4)

    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop         # if i >= n_vec, go to scalar loop

    # Vector body: y[i:i+3] += a * x[i:i+3]
    vmulpd  (%rsi, %rcx, 8), %ymm0, %ymm1   # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1   # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)          # y[i..i+3] = ymm1

    addq    $4, %rcx              # i += 4
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lend                 # if i >= n, finish

    # Scalar body: y[i] += a * x[i]
    vmovsd  (%rsi, %rcx, 8), %xmm1        # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1           # xmm1 = a * x[i]
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)        # y[i] = xmm1

    addq    $1, %rcx              # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                    # clean upper YMM state for legacy SSE callers
    ret

.size axpy, .-axpy
