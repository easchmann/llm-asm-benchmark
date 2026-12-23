.text
.globl axpy
.type axpy, @function
axpy:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double *)
    # RDX = y (double *)

    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4 (end index for vector loop)
    xorq    %rcx, %rcx            # rcx = i = 0

    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a] (AVX2)

.Lvector_loop:
    cmpq    %rax, %rcx
    jae     .Lscalar_loop         # if i >= n_vec, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1        # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1           # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)        # store y[i..i+3]

    addq    $4, %rcx              # i += 4
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx            # compare i with original n
    jae     .Ldone                # if i >= n, finish

    vmovsd  (%rsi, %rcx, 8), %xmm1        # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1           # xmm1 = a * x[i] (low 64 bits of xmm0)
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)        # store y[i]

    incq    %rcx                  # i += 1
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
