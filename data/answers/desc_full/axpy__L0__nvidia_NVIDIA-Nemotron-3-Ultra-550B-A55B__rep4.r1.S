.section .text
.globl axpy
.type axpy, @function
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar 'a' to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration (256-bit / 4*64)
    # rax = largest multiple of 4 <= n
    movq %rdi, %rax
    andq $-4, %rax
    # rcx = element index
    xorq %rcx, %rcx
    testq %rax, %rax
    jz .L_scalar

.L_vector_loop:
    # Load x[i..i+3]
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Load y[i..i+3]
    vmovupd (%rdx, %rcx, 8), %ymm2
    # ymm1 = a * x
    vmulpd %ymm0, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd %ymm1, %ymm2, %ymm1
    # Store y[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)

    addq $4, %rcx
    cmpq %rcx, %rax
    jne .L_vector_loop

.L_scalar:
    # Remainder loop: process remaining 0..3 elements
    # rcx = remainder count = n - rax
    movq %rdi, %rcx
    subq %rax, %rcx
    jz .L_end

    # rax holds the starting index for scalar loop
.L_scalar_loop:
    movsd (%rsi, %rax, 8), %xmm1   # load x[i]
    mulsd %xmm0, %xmm1             # xmm1 = a * x[i] (xmm0 low 64b holds 'a')
    addsd (%rdx, %rax, 8), %xmm1   # xmm1 += y[i]
    movsd %xmm1, (%rdx, %rax, 8)   # store y[i]
    incq %rax
    decq %rcx
    jnz .L_scalar_loop

.L_end:
    # Clean upper YMM state for ABI compliance (transition to SSE/legacy code)
    vzeroupper
    ret

.size axpy, .-axpy
