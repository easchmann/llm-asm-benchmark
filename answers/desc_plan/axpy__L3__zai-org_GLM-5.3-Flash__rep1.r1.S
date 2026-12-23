# axpy: y[i] += a * x[i], for i in [0, n)
# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64 args: n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
# GNU assembler, AT&T syntax. AVX (256-bit) main loop, AVX scalar tail.
# No AVX-512, no AVX2, no calls, no stack frame.

    .text
    .globl axpy
    .type   axpy, @function
axpy:
    # Build %ymm0 = [a, a, a, a]
    vunpcklpd  %xmm0, %xmm0, %xmm0          # %xmm0 = [a, a] (low lane still = a)
    vinsertf128 $1, %xmm0, %ymm0, %ymm0     # %ymm0 = [a, a, a, a]

    # Split n into vector part (multiple of 4) and scalar remainder
    movq    %rdi, %rax
    andq    $3, %rax                        # %rax = n & 3 (remainder, 0..3)
    subq    %rax, %rdi                      # %rdi = n - (n & 3), multiple of 4
    movq    %rdi, %rcx                      # %rcx = running vector-element count
    testq   %rcx, %rcx
    jz      .Ltail

    # Main loop: process 4 doubles per iteration
    .p2align 4
.Lvec:
    vmovupd (%rsi), %ymm1                   # x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1             # a * x[i..i+3]
    vmovupd (%rdx), %ymm2                   # old y[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2             # y + a*x
    vmovupd %ymm2, (%rdx)                   # store back
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    jnz     .Lvec

.Ltail:
    # Handle the last (n & 3) elements one at a time
    testq   %rax, %rax
    jz      .Ldone
    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm1                   # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1             # a * x[i]  (low lane of %xmm0 = a)
    vmovsd  (%rdx), %xmm2                   # old y[i]
    vaddsd  %xmm1, %xmm2, %xmm2             # y[i] + a*x[i]
    vmovsd  %xmm2, (%rdx)                   # store back
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
