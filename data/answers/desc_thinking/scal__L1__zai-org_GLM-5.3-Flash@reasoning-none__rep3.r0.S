/* void scal(long n, double a, double *x)
 *
 * x[i] = a * x[i] for i in [0, n)
 *
 * System V AMD64 calling convention:
 *   rdi  = n          (n >= 1, runtime value)
 *   xmm0 = a          (double, low 64 bits)
 *   rsi  = x          (pointer to n doubles, in/out)
 *
 * Strategy: AVX vector loop, 4 doubles per iteration (loads/stores are
 * unaligned, so no alignment assumptions on x), followed by a scalar
 * AVX tail loop for the remainder n % 4.
 * Only caller-saved registers are used; this is a leaf function.
 */

    .text
    .globl  scal
    .type   scal, @function
    .balign 16
scal:
    /* ymm0 = {a, a, a, a}: broadcast the low 64 bits of xmm0 (AVX2) */
    vbroadcastsd    %xmm0, %ymm0
    /* xmm1 = {a, a}: keep 'a' safe for the scalar remainder loop
       (the tail loop must not clobber 'a', so it works out of xmm1) */
    vmovddup        %xmm0, %xmm1

    /* Split n into a vector count and a scalar remainder. */
    movq    %rdi, %rcx              /* rcx = n                      */
    andq    $-4,  %rcx              /* rcx = 4 * (n / 4): vectorized part */
    andq    $3,   %rdi              /* rdi = n % 4: remainder (0..3)      */

    /* ---- Vector loop: 4 doubles at a time ---- */
    testq   %rcx, %rcx
    je      .Ltail
.Lvecloop:
    vmulpd  (%rsi), %ymm0, %ymm2    /* ymm2 = a * x[i..i+3]         */
    vmovupd %ymm2, (%rsi)           /* store unaligned              */
    addq    $32, %rsi
    subq    $4,  %rcx
    jne     .Lvecloop

    /* ---- Scalar tail: 1 double at a time ---- */
.Ltail:
    testq   %rdi, %rdi
    je      .Ldone
.Ltailloop:
    vmulsd  (%rsi), %xmm1, %xmm2    /* xmm2 = a * x[i]              */
    vmovsd  %xmm2, (%rsi)
    addq    $8,  %rsi
    subq    $1,  %rdi
    jne     .Ltailloop

.Ldone:
    vzeroupper                      /* clear AVX state before return */
    ret

    .size   scal, .-scal

    /* Mark stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
