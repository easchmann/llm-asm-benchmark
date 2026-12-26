# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
# Computes y = alpha * (A * x) + beta * (B * x).
# tmp is not needed; y[i] is computed directly per row.
#
# System V AMD64 registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y

    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4
gesummv:
    # Broadcast alpha and beta into all lanes.
    vbroadcastsd    ymm5, xmm0          # ymm5 = alpha (AVX2 broadcast)
    vbroadcastsd    ymm6, xmm1          # ymm6 = beta

    mov             r10, rdi
    and             r10, -4             # r10 = n & ~3  (vectorizable count)
    mov             r11, rdi
    shl             r11, 3              # r11 = n * 8   (row stride in bytes)

    mov             rcx, rdi            # rcx = row counter (i = n .. 1)

.row_loop:
    # Per-row accumulators
    vxorpd          ymm0, ymm0, ymm0    # vector acc for A-row dot x
    vxorpd          ymm1, ymm1, ymm1    # vector acc for B-row dot x
    vxorpd          xmm2, xmm2, xmm2    # scalar acc for A-row tail
    vxorpd          xmm3, xmm3, xmm3    # scalar acc for B-row tail
    xor             eax, eax            # j = 0

    # ---- vector main loop: process 4 elements of the row ----
    test            r10, r10
    jz              .Ltail
.Lvec_loop:
    vmovupd         ymm4, [rsi + rax*8]     # A[i][j..j+3]
    vmovupd         ymm7, [rdx + rax*8]     # B[i][j..j+3]
    vmovupd         ymm13, [r8 + rax*8]     # x[j..j+3]
    vmulpd          ymm4, ymm4, ymm13       # A row * x
    vmulpd          ymm7, ymm7, ymm13       # B row * x
    vaddpd          ymm0, ymm0, ymm4
    vaddpd          ymm1, ymm1, ymm7
    add             rax, 4
    cmp             rax, r10
    jb              .Lvec_loop

    # ---- scalar tail loop: remaining 0..3 elements ----
.Ltail:
    cmp             rax, rdi
    jae             .Lreduce
.Ltail_loop:
    vmovsd          xmm4, [rsi + rax*8]     # A[i][j]
    vmulsd          xmm4, xmm4, [r8 + rax*8]
    vaddsd          xmm2, xmm2, xmm4
    vmovsd          xmm7, [rdx + rax*8]     # B[i][j]
    vmulsd          xmm7, xmm7, [r8 + rax*8]
    vaddsd          xmm3, xmm3, xmm7
    inc             rax
    cmp             rax, rdi
    jb              .Ltail_loop

    # ---- horizontal reduction of the 4-lane vector accumulators ----
.Lreduce:
    vextractf128    xmm4, ymm0, 1           # xmm4 = [a2, a3]
    vaddpd          xmm0, xmm0, xmm4        # xmm0 = [a0+a2, a1+a3]
    vhaddpd         xmm0, xmm0, xmm0        # xmm0[0] = total sum
    vaddsd          xmm0, xmm0, xmm2        # add scalar tail (A)

    vextractf128    xmm4, ymm1, 1
    vaddpd          xmm1, xmm1, xmm4
    vhaddpd         xmm1, xmm1, xmm1
    vaddsd          xmm1, xmm1, xmm3        # add scalar tail (B)

    # ---- y[i] = alpha * dotA + beta * dotB ----
    vmulsd          xmm0, xmm0, xmm5        # alpha * (A[i][:] . x)
    vmulsd          xmm1, xmm1, xmm6        # beta  * (B[i][:] . x)
    vaddsd          xmm0, xmm0, xmm1
    vmovsd          [r9], xmm0

    # Advance: next row of A and B, next element of y.
    add             r9, 8
    add             rsi, r11
    add             rdx, r11
    dec             rcx
    jnz             .row_loop

    ret

    .size gesummv, . - gesummv
