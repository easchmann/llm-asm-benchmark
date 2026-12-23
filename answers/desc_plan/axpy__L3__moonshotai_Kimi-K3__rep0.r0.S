# axpy: y[i] += a * x[i] for i in 0..n-1
#
# System V AMD64 calling convention:
#   rdi = n (long)
#   xmm0 = a (double)
#   rsi = x (const double *)
#   rdx = y (double *)
#
# Strategy: 256-bit AVX main loop (4 doubles per iteration) with the
# multiplier broadcast by AVX2's vbroadcastsd, followed by a scalar
# VEX-encoded tail for the remaining n & 3 elements. All memory
# accesses are unaligned forms; only elements 0..n-1 are ever touched.

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # ---- compute loop trip counts ----
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = q = n >> 2  (vector iterations)
    movq    %rdi, %r8
    andq    $3, %r8                 # r8  = r = n & 3   (scalar tail iterations)

    # ---- broadcast a into all four lanes of ymm1 ----
    vbroadcastsd %xmm0, %ymm1       # ymm1 = {a, a, a, a}; xmm0 keeps scalar a

    # ---- skip vector loop if n < 4 ----
    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lvec_loop:                         # handles elements 4k..4k+3 per iteration
    vmovupd (%rsi), %ymm2           # ymm2 = x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = a * x[i..i+3]
    vaddpd  (%rdx), %ymm2, %ymm2    # ymm2 = a*x[i..i+3] + y[i..i+3]
    vmovupd %ymm2, (%rdx)           # y[i..i+3] = result
    addq    $32, %rsi               # advance x by 4 doubles
    addq    $32, %rdx               # advance y by 4 doubles
    decq    %rcx
    jne     .Lvec_loop

.Ltail:
    # ---- skip scalar loop if n was a multiple of 4 ----
    testq   %r8, %r8
    je      .Ldone

    .p2align 4
.Lscalar_loop:                      # handles elements 4q..n-1, one at a time
    vmovsd  (%rsi), %xmm2           # xmm2 = x[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = a * x[i]
    vaddsd  (%rdx), %xmm2, %xmm2    # xmm2 = a*x[i] + y[i]
    vmovsd  %xmm2, (%rdx)           # y[i] = result
    addq    $8, %rsi                # advance x by 1 double
    addq    $8, %rdx                # advance y by 1 double
    decq    %r8
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                      # clear upper YMM state before returning
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
