.section .text
.globl axpy
.type axpy, @function
axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar 'a' to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd ymm0, xmm0

    # Vector loop: process 4 doubles per iteration (256-bit / 4*64)
    # rax = largest multiple of 4 <= n
    mov rax, rdi
    and rax, -4
    # rcx = element index
    xor rcx, rcx
    test rax, rax
    jz .L_scalar

.L_vector_loop:
    # Load x[i..i+3]
    vmovupd ymm1, (%rsi, %rcx, 8)
    # Load y[i..i+3]
    vmovupd ymm2, (%rdx, %rcx, 8)
    # ymm1 = a * x
    vmulpd ymm1, ymm0, ymm1
    # ymm1 = a*x + y
    vaddpd ymm1, ymm1, ymm2
    # Store y[i..i+3]
    vmovupd (%rdx, %rcx, 8), ymm1

    add rcx, 4
    cmp rcx, rax
    jne .L_vector_loop

.L_scalar:
    # Remainder loop: process remaining 0..3 elements
    # rcx = current index (multiple of 4)
    # rax = vector_end_index (multiple of 4)
    # remainder count = n - rax
    mov rcx, rdi
    sub rcx, rax
    jz .L_end

    # rax holds the starting index for scalar loop
.L_scalar_loop:
    movsd xmm1, (%rsi, %rax, 8)   # load x[i]
    mulsd xmm1, xmm0              # xmm1 = a * x[i] (xmm0 low 64b holds 'a')
    addsd xmm1, (%rdx, %rax, 8)   # xmm1 += y[i]
    movsd (%rdx, %rax, 8), xmm1   # store y[i]
    inc rax
    dec rcx
    jnz .L_scalar_loop

.L_end:
    # Clean upper YMM state for ABI compliance (transition to SSE/legacy code)
    vzeroupper
    ret

.size axpy, .-axpy
