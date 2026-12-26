# void scal(long n, double a, double *x)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Multiplies each of the n doubles in x by a, in place.
# Uses AVX for 4-wide vector processing, scalar tail for the remainder.

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast the scalar multiplier to all lanes of a YMM register
    vbroadcastsd    %xmm0, %ymm0

    # --- Vector loop: process 4 doubles per iteration ---
.Lvec_loop:
    cmp     $4, %rdi            # fewer than 4 elements left?
    jl      .Ltail
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)       # unaligned stores are fine
    add     $32, %rsi           # advance pointer by 4 doubles
    sub     $4, %rdi            # 4 fewer elements remain
    jne     .Lvec_loop

    # --- Scalar tail: process remaining 0..3 doubles ---
.Ltail:
    test    %rdi, %rdi
    je      .Ldone
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jne     .Ltail

.Ldone:
    vzeroupper                  # clear upper YMM bits before returning
    ret

    .size   scal, .-scal
