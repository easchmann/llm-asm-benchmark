/* void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   n : %rdi
 *   a : %xmm0
 *   x : %rsi
 *
 * Computes x[i] = a * x[i] for i = 0..n-1, in place.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1         # ymm1 = {a, a, a, a}

    # ---- main loop: 16 doubles per iteration ----
    movq    %rdi, %rcx
    shrq    $4, %rcx                  # rcx = n / 16
    je      .Lblk4
    .p2align 4
.Lloop16:
    vmulpd  (%rsi), %ymm1, %ymm0
    vmovupd %ymm0, (%rsi)
    vmulpd  32(%rsi), %ymm1, %ymm0
    vmovupd %ymm0, 32(%rsi)
    vmulpd  64(%rsi), %ymm1, %ymm0
    vmovupd %ymm0, 64(%rsi)
    vmulpd  96(%rsi), %ymm1, %ymm0
    vmovupd %ymm0, 96(%rsi)
    addq    $128, %rsi
    decq    %rcx
    jne     .Lloop16

    # ---- 4 doubles per iteration ----
.Lblk4:
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andq    $3, %rcx                  # rcx = (n % 16) / 4
    je      .Ltail
.Lloop4:
    vmulpd  (%rsi), %ymm1, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jne     .Lloop4

    # ---- scalar tail (0..3 elements) ----
.Ltail:
    andq    $3, %rdi
    je      .Ldone
.Ltail_loop:
    vmulsd  (%rsi), %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
