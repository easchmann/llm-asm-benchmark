# ---------------------------------------------------------------------------
# void axpy(long n, double a, const double *x, double *y)
#
#   for (long i = 0; i < n; i++)
#       y[i] = a * x[i] + y[i];
#
# System V AMD64 (Linux) argument registers:
#   rdi  = n        (long, signed 64-bit)
#   xmm0 = a        (first double argument)
#   rsi  = x        (const double *)
#   rdx  = y        (double *, input and output, does not overlap x)
#
# Strategy:
#   - Broadcast the scalar a once into ymm0.
#   - Vector loop: 4 doubles per iteration with AVX (256-bit).
#   - Scalar tail: remaining 0..3 elements with VEX-encoded scalar ops,
#     so no legacy-SSE/AVX state transitions occur.
#   - No callee-saved registers are touched, no stack is needed.
# ---------------------------------------------------------------------------

    .text
    .p2align 4                       # keep function entry 16-byte aligned
    .globl axpy
    .type  axpy, @function

axpy:
    test  %rdi, %rdi                 # n <= 0 -> nothing to do
    jle   .Ldone

    vbroadcastsd %xmm0, %ymm0        # ymm0 = { a, a, a, a }   (AVX2)

    mov   %rdi, %rcx                 # rcx = n
    and   $3, %rcx                   # rcx = n % 4  -> scalar tail count
    mov   %rdi, %rax                 # rax = n
    shr   $2, %rax                   # rax = n / 4  -> 256-bit block count
    test  %rax, %rax
    jz    .Ltail

.Lvector:                            # process 4 doubles per iteration
    vmovupd (%rsi), %ymm1            # load x[i .. i+3]   (unaligned ok)
    vmulpd  %ymm0, %ymm1, %ymm1      # a * x[i .. i+3]
    vaddpd  (%rdx), %ymm1, %ymm1     # ... + y[i .. i+3]  (load y)
    vmovupd %ymm1, (%rdx)            # store result back into y
    add     $32, %rsi                # advance x by 4 doubles
    add     $32, %rdx                # advance y by 4 doubles
    dec     %rax
    jne     .Lvector

.Ltail:                              # 0..3 remaining elements
    test  %rcx, %rcx
    jz    .Ldone
.Ltail_loop:
    vmovsd (%rsi), %xmm1             # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1       # a * x[i]
    vaddsd (%rdx), %xmm1, %xmm1      # ... + y[i]
    vmovsd %xmm1, (%rdx)             # store result back into y
    add    $8, %rsi                  # advance x by 1 double
    add    $8, %rdx                  # advance y by 1 double
    dec    %rcx
    jne    .Ltail_loop

.Ldone:
    vzeroupper                       # clear upper YMM halves for the caller
    ret

    .size axpy, .-axpy
