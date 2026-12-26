.text
.global axpy
.type axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# RDI = n (length)
# RSI = a (scalar)
# RDX = x (input vector)
# RCX = y (input/output vector)

axpy:
    test    %rdi, %rdi              # Check if n <= 0
    jle     .Lreturn

    vmovsd  %xmm1, %xmm0            # Broadcast scalar 'a' (in xmm1) to ymm0 for vector ops
    vbroadcastsd %xmm0, %ymm0       # ymm0 = [a, a, a, a]

    mov     %rdi, %r8               # r8 = n (loop counter)
    shr     $2, %r8                 # r8 = n / 4 (number of 4-element chunks)
    je      .Lscalar_loop           # If n < 4, skip vector loop

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rdx), %ymm1           # ymm1 = x[i..i+3]
    # Load 4 doubles from y
    vmovupd (%rcx), %ymm2           # ymm2 = y[i..i+3]
    # ymm1 = a * x
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rcx)

    add     $32, %rdx               # x += 4 * 8
    add     $32, %rcx               # y += 4 * 8
    dec     %r8
    jne     .Lvector_loop

    # Handle remainder (n % 4)
    and     $3, %rdi                # rdi = n % 4
    je      .Lreturn

.Lscalar_loop:
    vmovsd  (%rdx), %xmm1           # Load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd  (%rcx), %xmm1, %xmm1    # + y[i]
    vmovsd  %xmm1, (%rcx)           # Store y[i]
    add     $8, %rdx
    add     $8, %rcx
    dec     %rdi
    jne     .Lscalar_loop

.Lreturn:
    vzeroupper                      # Clean upper YMM state for ABI compatibility
    ret

.size axpy, .-axpy
