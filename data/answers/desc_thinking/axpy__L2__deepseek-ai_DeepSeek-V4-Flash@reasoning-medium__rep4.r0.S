    .text
    .globl axpy
    .type axpy, @function
axpy:
    # System V AMD64: rdi=n, xmm0=a, rsi=x, rdx=y
    # n >= 1, x and y are pointers to arrays of n doubles

    # If fewer than 4 elements, handle with scalar loop
    cmpq $4, %rdi
    jl  .Lscalar_tail

    # Broadcast scalar a into all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Vector loop: process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi), %ymm2      # x[0..3]
    vmovupd (%rdx), %ymm3      # y[0..3]
    vmulpd  %ymm1, %ymm2, %ymm2 # ymm2 = a * x
    vaddpd  %ymm2, %ymm3, %ymm3 # ymm3 = y + a*x
    vmovupd %ymm3, (%rdx)      # store result

    addq    $32, %rsi          # advance by 4 doubles
    addq    $32, %rdx
    subq    $4, %rdi           # remaining count
    cmpq    $4, %rdi
    jge     .Lvector_loop

.Lscalar_tail:
    # Handle the remaining 0..3 elements
    testq   %rdi, %rdi
    jle     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2      # x[i]
    vmovsd  (%rdx), %xmm3      # y[i]
    vmulsd  %xmm0, %xmm2, %xmm2 # xmm2 = a * x
    vaddsd  %xmm2, %xmm3, %xmm3 # xmm3 = y + a*x
    vmovsd  %xmm3, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                 # avoid AVX-SSE transition penalty
    ret

.size axpy, .-axpy
