    .text
    .globl  scal
    .type   scal, @function

# void scal(long n, double a, double *x)
#   rdi  = n          (n >= 1)
#   xmm0 = a
#   rsi  = x (base pointer, advanced in place)
# For each i in [0, n): x[i] = a * x[i].

scal:
    # Derive loop counts from n.
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4  (full 4-wide vector blocks)
    movq    %rdi, %rdx
    andq    $3, %rdx                # rdx = n % 4  (scalar tail count)

    # Broadcast a into all four lanes of ymm1 (xmm0 stays intact for the tail).
    vbroadcastsd %xmm0, %ymm1       # ymm1 = [a, a, a, a]   (AVX2 form)

    # Main loop: rcx iterations of 4 doubles each; skip if n < 4.
    testq   %rcx, %rcx
    je      .Ltail_check

.Lvector_loop:
    vmulpd  (%rsi), %ymm1, %ymm2    # ymm2 = a * x[k..k+3]  (folded unaligned load)
    vmovupd %ymm2, (%rsi)           # store scaled values back
    addq    $32, %rsi               # advance by 4 doubles
    decq    %rcx
    jne     .Lvector_loop

.Ltail_check:
    # Scalar tail: rdx (0..3) iterations; skip if n is a multiple of 4.
    testq   %rdx, %rdx
    je      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2           # load one double
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = a * x[k]
    vmovsd  %xmm2, (%rsi)           # store it back
    addq    $8, %rsi                # advance by 1 double
    decq    %rdx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                      # avoid SSE/AVX transition penalty for caller
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
