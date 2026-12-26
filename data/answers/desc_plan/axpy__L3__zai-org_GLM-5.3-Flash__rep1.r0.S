# axpy: y[i] += a * x[i], for i in [0, n)
# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64 args: n -> rdi, a -> xmm0, x -> rsi, y -> rdx
# Uses AVX (256-bit) for the main loop, scalar SSE/AVX ops for the tail.
# No AVX-512, no AVX2, no calls, no stack frame.

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    # Build ymm0 = [a, a, a, a]
    vunpcklpd  xmm0, xmm0, xmm0        # xmm0 = [a, a]  (low lane still = a)
    vinsertf128 ymm0, ymm0, xmm0, 0x1  # ymm0 = [a, a, a, a]

    # Split n into vector part (multiple of 4) and scalar remainder
    mov    rax, rdi
    and    rax, 3                      # rax = n & 3 (remainder, 0..3)
    sub    rdi, rax                    # rdi = n - (n & 3), multiple of 4
    mov    rcx, rdi                    # rcx = running vector-element count
    test   rcx, rcx
    jz     .Ltail

    # Main loop: process 4 doubles per iteration
    .p2align 4
.Lvec:
    vmovupd ymm1, [rsi]                # x[i..i+3]
    vmulpd  ymm1, ymm1, ymm0           # a * x[i..i+3]
    vmovupd ymm2, [rdx]                # old y[i..i+3]
    vaddpd  ymm2, ymm2, ymm1           # y + a*x
    vmovupd [rdx], ymm2                # store back
    add     rsi, 32
    add     rdx, 32
    sub     rcx, 4
    jnz     .Lvec

.Ltail:
    # Handle the last (n & 3) elements one at a time
    test   rax, rax
    jz     .Ldone
    .p2align 4
.Ltail_loop:
    vmovsd xmm1, [rsi]                 # x[i]
    vmulsd xmm1, xmm1, xmm0            # a * x[i]  (xmm0 low lane = a)
    vmovsd xmm2, [rdx]                 # old y[i]
    vaddsd xmm2, xmm2, xmm1            # y[i] + a*x[i]
    vmovsd [rdx], xmm2                 # store back
    add    rsi, 8
    add    rdx, 8
    dec    rax
    jnz    .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
