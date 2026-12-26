# axpy: y += a * x, elementwise, in place.
# void axpy(long n, double a, const double *x, double *y)
#
# System V x86-64 calling convention:
#   rdi = n        (long)
#   xmm0 = a       (double)
#   rsi = x        (const double *)
#   rdx = y        (double *)
#
# Uses AVX (256-bit) for the main loop, scalar AVX for the tail.
# x and y are guaranteed not to overlap; n >= 1.

    .text
    .globl axpy
axpy:
    # rax = number of elements handled by the scalar tail (n % 4)
    mov     rax, rdi
    and     rax, 3

    # r8  = number of elements to process in the vector loop (n - n%4)
    mov     r8, rdi
    sub     r8, rax

    # Broadcast the scalar a into all four lanes of ymm0:
    #   xmm0 = [a, a]      (VUNPCKLPD, low 128 bits)
    #   ymm0 = [a, a, a, a] (copy low 128 bits into the high 128 bits)
    vunpcklpd xmm0, xmm0, xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1

    # --- Vector loop: 4 doubles per iteration ---
    test    r8, r8
    jz      .Ltail
.Lvec_loop:
    vmovupd ymm1, [rsi]        # load x[0..3]
    vmulpd  ymm1, ymm1, ymm0   # a * x[0..3]
    vaddpd  ymm1, ymm1, [rdx]  # + y[0..3]
    vmovupd [rdx], ymm1        # store back into y[0..3]
    add     rsi, 32
    add     rdx, 32
    sub     r8, 4
    jnz     .Lvec_loop

.Ltail:
    # --- Scalar tail: 0..3 remaining elements, one per iteration ---
    test    rax, rax
    jz      .Ldone
.Ltail_loop:
    vmovsd  xmm1, [rsi]        # load x[i]
    vmulsd  xmm1, xmm1, xmm0   # a * x[i]  (only low lane holds the value)
    vaddsd  xmm1, xmm1, [rdx]  # + y[i]
    vmovsd  [rdx], xmm1        # store y[i]
    add     rsi, 8
    add     rdx, 8
    dec     rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
