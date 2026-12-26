# axpy: y[i] = a * x[i] + y[i], for i = 0..n-1
# System V x86-64: n in rdi, a in xmm0, x in rsi, y in rdx

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # rcx = n & 3  -> number of leading scalar remainder elements
    movq    %rdi, %rcx
    andq    $3, %rcx

    # broadcast a once for the vector loop (does not disturb xmm0)
    vbroadcastsd %xmm0, %ymm2

    # ---- scalar prefix loop: handle n & 3 elements first ----
    testq   %rcx, %rcx
    jz      .Lvector_start
.Lscalar:
    vmovsd  (%rsi), %xmm1          # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1    # a * x[i]
    vaddsd  (%rdx), %xmm1, %xmm1   # a * x[i] + y[i]
    vmovsd  %xmm1, (%rdx)          # y[i] = result
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar

.Lvector_start:
    # rax = n >> 2  -> number of full 4-double vector iterations
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Ldone
.Lvector:
    vmovupd (%rsi), %ymm1          # load x[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1    # a * x[i..i+3]
    vaddpd  (%rdx), %ymm1, %ymm1   # a * x[i..i+3] + y[i..i+3]
    vmovupd %ymm1, (%rdx)          # store y[i..i+3]
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvector

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
