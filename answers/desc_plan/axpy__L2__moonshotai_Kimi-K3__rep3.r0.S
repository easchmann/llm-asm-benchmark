# axpy: y = a * x + y  (double precision, length n)
# System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y
    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    vbroadcastsd    %xmm0, %ymm0        # ymm0 = (a, a, a, a); xmm0 low lane still = a

    movq    %rdi, %rcx
    shrq    $2, %rcx                    # rcx = n >> 2  (full 4-double groups)
    movq    %rdi, %r8
    andq    $3, %r8                     # r8  = n & 3   (remaining 0..3 elements)

    testq   %rcx, %rcx
    jz      .Ltail                      # skip main loop if fewer than 4 elements

.Lloop:                                 # processes 4 doubles (32 bytes) per iteration
    vmovupd (%rsi), %ymm1               # ymm1 = x[i .. i+3]
    vmovupd (%rdx), %ymm2               # ymm2 = y[i .. i+3]
    vmulpd  %ymm0, %ymm1, %ymm1         # ymm1 = a * x[i .. i+3]
    vaddpd  %ymm1, %ymm2, %ymm2         # ymm2 = y + a*x
    vmovupd %ymm2, (%rdx)               # store y[i .. i+3]
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop

.Ltail:
    testq   %r8, %r8
    jz      .Ldone                      # nothing left if n was a multiple of 4

.Ltail_loop:                            # processes 1 double (8 bytes) per iteration
    vmovsd  (%rsi), %xmm1               # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]
    vaddsd  (%rdx), %xmm1, %xmm1        # xmm1 = a*x[i] + y[i]
    vmovsd  %xmm1, (%rdx)               # store y[i]
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                          # avoid AVX->SSE transition penalties
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
