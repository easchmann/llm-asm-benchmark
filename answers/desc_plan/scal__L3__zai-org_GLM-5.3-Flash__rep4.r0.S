# void scal(long n, double a, double *x)
#   Multiplies every element of x[0..n-1] by a, in place.
#
# Calling convention: System V AMD64
#   n -> rdi, a -> xmm0, x -> rsi
#
# Strategy (per plan):
#   - AVX 256-bit vector loop: 4 doubles per iteration (vmovupd / vmulpd).
#   - SSE2 scalar tail loop for the remaining n % 4 elements (movsd / mulsd).
#   - ymm2 holds the broadcast multiplier; xmm0 kept intact for the tail loop.
#   - All used registers (rax, rdx, rsi, rdi, xmm0-2, ymm0-2) are
#     caller-saved, so no stack frame is needed.
#   - vzeroupper before ret to avoid AVX/SSE transition penalties.

    .text
    .globl  scal
    .type   scal, @function

scal:
    # rax = number of elements handled by the vector loop (n & ~3)
    movq    %rdi, %rax
    andq    $-4, %rax

    # rdi = number of tail elements (n & 3) - retained for the scalar loop
    andq    $3, %rdi

    # Broadcast a into all four lanes of ymm2 (AVX2 register form).
    # xmm0 is left untouched so the scalar tail can use mulsd directly.
    vbroadcastsd %xmm0, %ymm2

    # Skip the vector loop entirely if there are fewer than 4 elements.
    testq   %rax, %rax
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    jnz     .Lvec_loop

.Ltail:
    # rsi now points at element index nv = n - (n & 3).
    # Zero or 1-3 elements remain.
    testq   %rdi, %rdi
    jz      .Ldone

.Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
