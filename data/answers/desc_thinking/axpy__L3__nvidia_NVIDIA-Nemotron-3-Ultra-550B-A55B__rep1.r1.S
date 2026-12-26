.section .text
.globl axpy
.type axpy, @function
.align 32
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # RDI = n
    # XMM0 = a
    # RSI = x
    # RDX = y

    # Broadcast scalar 'a' to vector registers using vpbroadcastq (AVX2)
    # vpbroadcastq broadcasts the low 64 bits of the source XMM to all lanes of the destination.
    vpbroadcastq %xmm0, %ymm0      # YMM0 = [a, a, a, a]
    vpbroadcastq %xmm0, %xmm3      # XMM3 = [a, a]

    # Check if we can run the AVX2 loop (4 elements)
    cmpq $4, %rdi
    jl .L_sse_loop

.L_avx_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1          # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2          # ymm2 = y[i..i+3]

    # Compute a*x + y
    vmulpd %ymm0, %ymm1, %ymm1     # ymm1 = a * x
    vaddpd %ymm1, %ymm2, %ymm2     # ymm2 = a*x + y

    # Store result to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers and counter
    addq $32, %rsi                 # x += 4 * sizeof(double)
    addq $32, %rdx                 # y += 4 * sizeof(double)
    subq $4, %rdi                  # n -= 4

    cmpq $4, %rdi
    jae .L_avx_loop

.L_sse_loop:
    # Check if we can run the SSE loop (2 elements)
    cmpq $2, %rdi
    jl .L_scalar_loop

    # Load 2 doubles from x and y
    vmovupd (%rsi), %xmm1          # xmm1 = x[i..i+1]
    vmovupd (%rdx), %xmm2          # xmm2 = y[i..i+1]

    # Compute a*x + y
    vmulpd %xmm3, %xmm1, %xmm1     # xmm1 = a * x
    vaddpd %xmm1, %xmm2, %xmm2     # xmm2 = a*x + y

    # Store result to y
    vmovupd %xmm2, (%rdx)

    # Advance pointers and counter
    addq $16, %rsi                 # x += 2 * sizeof(double)
    addq $16, %rdx                 # y += 2 * sizeof(double)
    subq $2, %rdi                  # n -= 2

.L_scalar_loop:
    # Process final element if n == 1
    cmpq $1, %rdi
    jl .L_done

    vmovsd (%rsi), %xmm1           # Load x
    vmovsd (%rdx), %xmm2           # Load y
    vmulsd %xmm0, %xmm1, %xmm1     # xmm1 = a * x
    vaddsd %xmm1, %xmm2, %xmm2     # xmm2 = a*x + y
    vmovsd %xmm2, (%rdx)           # Store y

.L_done:
    ret

.size axpy, .-axpy
