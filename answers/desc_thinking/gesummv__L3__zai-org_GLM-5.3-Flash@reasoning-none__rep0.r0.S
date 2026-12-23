# =============================================================================
#  gesummv:  y = alpha * A * x + beta * B * x
#
#  A and B are n x n row-major (element (i,j) at index i*n + j),
#  x and y have n elements, tmp is scratch (unused here).
#
#      per row i:   t = sum_j A[i][j]*x[j]
#                   u = sum_j B[i][j]*x[j]
#                   y[i] = alpha * t + beta * u
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses only VEX-encoded AVX (no AVX-512), leaf function, pure SIMD/scalar.
#
#  Register map on entry:
#      rdi  = n      xmm0 = alpha
#      rsi  = A      xmm1 = beta
#      rdx  = B      rcx  = tmp   r8 = x   r9 = y
#
#  Internal register usage:
#      r10 = n              (persists across the row loop)
#      r11 = x base         (persists)
#      rdi = row stride in bytes = 8*n (persists)
#      rcx = rows remaining (persists)
#      rsi = cursor into A (walks the matrix row after row, 8*n bytes/row)
#      rdx = cursor into B (same)
#      r9  = cursor into y (advances 8 bytes per row)
#      rax, r8 = per-row scratch (block count, x cursor)
#      ymm2, ymm3 = two dot-product accumulators for the A row
#      ymm4, ymm5 = two dot-product accumulators for the B row
#      xmm0/xmm1 (alpha/beta) are never clobbered
# =============================================================================

    .text
    .p2align 5
    .globl gesummv
    .type  gesummv, @function
gesummv:
    movq   %rdi, %r10                 # r10 = n
    movq   %r8,  %r11                 # r11 = x (base pointer)
    shlq   $3,   %rdi                 # rdi = 8*n : row stride in bytes
    movq   %r10, %rcx                 # rcx = row counter

.Lrow:
    vxorpd %ymm2, %ymm2, %ymm2        # accA0 = 0
    vxorpd %ymm3, %ymm3, %ymm3        # accA1 = 0
    vxorpd %ymm4, %ymm4, %ymm4        # accB0 = 0
    vxorpd %ymm5, %ymm5, %ymm5        # accB1 = 0
    movq   %r11, %r8                  # r8 = x cursor (restarts every row)

    movq   %r10, %rax
    shrq   $2,   %rax                 # rax = number of 4-column blocks (nb)
    testq  %rax, %rax
    je     .Ltail                     # n < 4: everything goes to scalar tail

    testb  $1,   %al                  # odd number of blocks?
    je     .Lvloop

    # ---- one 4-column block (odd leftover) ----
    vmovupd (%rsi), %ymm6             # a  = A[i][j..j+3]
    vmovupd (%rdx), %ymm7             # b  = B[i][j..j+3]
    vmovupd (%r8),  %ymm8             # xv = x[j..j+3]
    addq   $32, %rsi
    addq   $32, %rdx
    addq   $32, %r8
    vmulpd %ymm6,  %ymm8, %ymm12
    vaddpd %ymm12, %ymm2, %ymm2       # accA0 += a * xv
    vmulpd %ymm7,  %ymm8, %ymm12
    vaddpd %ymm12, %ymm4, %ymm4       # accB0 += b * xv
    subq   $1,  %rax                  # remaining count is now even
    je     .Ltail

    .p2align 4
.Lvloop:                              # two 4-column blocks per iteration
    vmovupd (%rsi),   %ymm6           # a1 = A[i][j..j+3]
    vmovupd (%rdx),   %ymm7           # b1 = B[i][j..j+3]
    vmovupd (%r8),    %ymm11          # x1 = x[j..j+3]
    vmovupd 32(%rsi), %ymm9           # a2 = A[i][j+4..j+7]
    vmovupd 32(%rdx), %ymm10          # b2 = B[i][j+4..j+7]
    vmovupd 32(%r8),  %ymm8           # x2 = x[j+4..j+7]
    addq   $64, %rsi
    addq   $64, %rdx
    addq   $64, %r8
    vmulpd %ymm6,  %ymm11, %ymm12
    vaddpd %ymm12, %ymm2,  %ymm2      # accA0 += a1 * x1
    vmulpd %ymm7,  %ymm11, %ymm12
    vaddpd %ymm12, %ymm4,  %ymm4      # accB0 += b1 * x1
    vmulpd %ymm9,  %ymm8,  %ymm13
    vaddpd %ymm13, %ymm3,  %ymm3      # accA1 += a2 * x2
    vmulpd %ymm10, %ymm8,  %ymm13
    vaddpd %ymm13, %ymm5,  %ymm5      # accB1 += b2 * x2
    subq   $2,  %rax
    jne    .Lvloop

.Ltail:
    # ---- scalar finish for the last (n & 3) columns ----
    vxorpd %xmm6, %xmm6, %xmm6        # tsc = 0 (A-part tail sum)
    vxorpd %xmm7, %xmm7, %xmm7        # usc = 0 (B-part tail sum)
    movq   %r10, %rax
    andq   $3,   %rax                 # remaining columns (0..3)
    je     .Lreduce

.Lsloop:
    vmovsd (%rsi), %xmm8              # a  = A[i][j]
    vmovsd (%r8),  %xmm9              # xv = x[j]
    vmovsd (%rdx), %xmm10             # b  = B[i][j]
    addq   $8,  %rsi
    addq   $8,  %rdx
    addq   $8,  %r8
    vmulsd %xmm8,  %xmm9,  %xmm12     # xv * a
    vaddsd %xmm12, %xmm6,  %xmm6      # tsc += a * x
    vmulsd %xmm10, %xmm9,  %xmm12     # xv * b
    vaddsd %xmm12, %xmm7,  %xmm7      # usc += b * x
    subq   $1,  %rax
    jne    .Lsloop

.Lreduce:
    # --- horizontal sum of the A accumulators ---
    vaddpd      %ymm3,  %ymm2,  %ymm2
    vextractf128 $1,   %ymm2,  %xmm12
    vaddpd      %xmm12, %xmm2,  %xmm2
    vunpckhpd   %xmm2,  %xmm2,  %xmm12
    vaddsd      %xmm12, %xmm2,  %xmm2 # t = sum_j A[i][j]*x[j]
    vaddsd      %xmm6,  %xmm2,  %xmm2 # t += tsc

    # --- horizontal sum of the B accumulators ---
    vaddpd      %ymm5,  %ymm4,  %ymm4
    vextractf128 $1,   %ymm4,  %xmm13
    vaddpd      %xmm13, %xmm4,  %xmm4
    vunpckhpd   %xmm4,  %xmm4,  %xmm13
    vaddsd      %xmm13, %xmm4,  %xmm4 # u = sum_j B[i][j]*x[j]
    vaddsd      %xmm7,  %xmm4,  %xmm4 # u += usc

    # --- y[i] = alpha * t + beta * u ---
    vmulsd      %xmm0,  %xmm2,  %xmm2 # t *= alpha
    vmulsd      %xmm4,  %xmm1,  %xmm12 # beta * u
    vaddsd      %xmm12, %xmm2,  %xmm2
    vmovsd      %xmm2,  (%r9)
    addq        $8,     %r9

    subq   $1, %rcx                   # next row
    jne    .Lrow

    vzeroupper
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack, "", @progbits
