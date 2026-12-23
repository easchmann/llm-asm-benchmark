.text
.global axpy
.type axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
# RDI = n (length)
# XMM1 = a (scalar)    <-- CORRECTED from XMM0
# RSI = x (input vector)
# RDX = y (input/output vector)

axpy:
    test    %rdi, %rdi              # Check if n <= 0
    jle     .Lreturn

    # Broadcast scalar 'a' from XMM1 (the actual argument register) to all lanes of YMM0
    vbroadcastsd %xmm1, %ymm0

    mov     %rdi, %rcx              # rcx = n (loop counter)
    shr     $2, %rcx                # rcx = n / 4 (number of 4-element chunks)
    je      .Lscalar_loop           # If n < 4, skip vector loop

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1           # ymm1 = x[i..i+3]
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm2           # ymm2 = y[i..i+3]
    # ymm1 = a * x
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rdx)

    add     $32, %rsi               # x += 4 * 8
    add     $32, %rdx               # y += 4 * 8
    dec     %rcx
    jne     .Lvector_loop

    # Handle remainder (n % 4)
    and     $3, %rdi                # rdi = n % 4
    je      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1           # Load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # a * x[i] (xmm0 holds broadcast 'a')
    vaddsd  (%rdx), %xmm1, %xmm1    # + y[i]
    vmovsd  %xmm1, (%rdx)           # Store y[i]
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lscalar_loop

.Lreturn:
    vzeroupper                      # Clean upper YMM state for ABI compatibility
    ret

.size axpy, .-axpy
