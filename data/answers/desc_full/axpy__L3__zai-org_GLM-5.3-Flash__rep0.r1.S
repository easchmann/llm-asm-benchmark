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
    .type   axpy, @function
axpy:
    # rax = number of elements handled by the scalar tail (n % 4)
    mov     %rdi, %rax
    and     $3, %rax

    # r8  = number of elements to process in the vector loop (n - n%4)
    mov     %rdi, %r8
    sub     %rax, %r8

    # Broadcast the scalar a into all four lanes of ymm0:
    #   xmm0 = [a, a]       (VUNPCKLPD, low 128 bits)
    #   ymm0 = [a, a, a, a] (copy low 128 bits into the high 128 bits)
    vunpcklpd %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # --- Vector loop: 4 doubles per iteration ---
    test    %r8, %r8
    jz      .Ltail
.Lvec_loop:
    vmovupd (%rsi), %ymm1          # load x[0..3]
    vmulpd  %ymm0, %ymm1, %ymm1    # a * x[0..3]
    vaddpd  (%rdx), %ymm1, %ymm1   # + y[0..3]
    vmovupd %ymm1, (%rdx)          # store back into y[0..3]
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %r8
    jnz     .Lvec_loop

.Ltail:
    # --- Scalar tail: 0..3 remaining elements, one per iteration ---
    test    %rax, %rax
    jz      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm1          # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1    # a * x[i]  (only low lane holds the value)
    vaddsd  (%rdx), %xmm1, %xmm1   # + y[i]
    vmovsd  %xmm1, (%rdx)          # store y[i]
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
