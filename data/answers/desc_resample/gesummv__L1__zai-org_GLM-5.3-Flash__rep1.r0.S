# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
#
# System V AMD64 calling convention:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push    %rbx
    push    %r12
    push    %r13

    # rbx  = n (row stride, element counts)
    # r12  = x base pointer (reset each row)
    # r13  = row loop counter
    mov     %rdi, %rbx
    mov     %r8,  %r12
    mov     %rdi, %r13

    # keep alpha / beta in volatile callee registers (leaf function, no calls)
    vmovapd %xmm0, %xmm8          # xmm8 = alpha
    vmovapd %xmm1, %xmm9          # xmm9 = beta

    # NOTE: because the inner loops advance the row pointers by exactly
    # n doubles, rsi/rdx automatically end up pointing at the next row.

.Louter:
    # reset per-row state
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator for A-row dot product
    vxorpd  %ymm1, %ymm1, %ymm1   # vector accumulator for B-row dot product
    vxorpd  %xmm6, %xmm6, %xmm6   # scalar accumulator for A tail
    vxorpd  %xmm7, %xmm7, %xmm7   # scalar accumulator for B tail
    mov     %r12, %r8             # x pointer back to x[0]

    # split inner loop count: r11 = n / 4 (vector), r10 = n % 4 (scalar)
    mov     %rbx, %r11
    mov     %r11, %r10
    shr     $2, %r11
    and     $3, %r10

    test    %r11, %r11
    je      .Ltail

    # ---- vectorized part: 4 doubles per iteration ----
.Lvec:
    vmovupd (%r8), %ymm2          # x[j..j+3]
    vmulpd  (%rsi), %ymm2, %ymm3  # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r8), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm5  # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $32, %r8
    add     $32, %rsi
    add     $32, %rdx
    dec     %r11
    jnz     .Lvec

.Ltail:
    test    %r10, %r10
    je      .Ldotsum

    # ---- scalar tail: remaining 0..3 elements ----
.Lscal:
    vmovsd  (%r8), %xmm2
    vmulsd  (%rsi), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    vmovsd  (%r8), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    add     $8, %r8
    add     $8, %rsi
    add     $8, %rdx
    dec     %r10
    jnz     .Lscal

    # ---- horizontal reduction of the vector accumulators ----
.Ldotsum:
    vextractf128 $1, %ymm0, %xmm2      # x lanes 2..3 of A accumulator
    vextractf128 $1, %ymm1, %xmm3      # lanes 2..3 of B accumulator
    vaddpd  %xmm2, %xmm0, %xmm0        # lanes: (a0+a2), (a1+a3)
    vaddpd  %xmm3, %xmm1, %xmm1        # lanes: (b0+b2), (b1+b3)
    vpermilpd $1, %xmm0, %xmm2         # xmm2[0] = a1+a3
    vpermilpd $1, %xmm1, %xmm3         # xmm3[0] = b1+b3
    vaddsd  %xmm2, %xmm0, %xmm0        # xmm0 = sum_j A[i][j]*x[j]  (+ tail below)
    vaddsd  %xmm3, %xmm1, %xmm1        # xmm1 = sum_j B[i][j]*x[j]
    vaddsd  %xmm6, %xmm0, %xmm0        # add scalar tail (A)
    vaddsd  %xmm7, %xmm1, %xmm1        # add scalar tail (B)

    # ---- combine into output ----
    vmovsd  %xmm0, (%rcx)              # tmp[i] = A-dot
    vmulsd  %xmm9, %xmm1, %xmm2        # beta * B-dot
    vmulsd  %xmm0, %xmm8, %xmm3        # alpha * tmp[i]
    vaddsd  %xmm2, %xmm3, %xmm3        # y[i] = alpha*tmp[i] + beta*Ydot
    vmovsd  %xmm3, (%r9)

    # advance single-element pointers; rsi/rdx already point at next row
    add     $8, %rcx
    add     $8, %r9
    dec     %r13
    jnz     .Louter

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gesummv, .-gesummv
