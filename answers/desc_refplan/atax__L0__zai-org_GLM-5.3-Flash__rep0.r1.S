# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64, GNU assembler, AT&T syntax.
#
# Register map on entry:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# Internal use:
#   rdi = remaining row count (counts down from m)
#   rdx = pointer to current row of A (advances by 8*n bytes per row)
#   r9  = pointer to tmp[i] (advances by 8 bytes per row)
#   r10 = column index j
#   r11 = n & -4  (end of the vectorized 4-wide part)
#   rax = 8*n (row stride in bytes), computed once
#   ymm0 = dot-product accumulator / broadcast scalar s
#   ymm1 = zero vector (used to clear y)
#   ymm2, ymm3 = temporaries
#   ymm4 = s broadcast to 4 lanes
#
# No callee-saved registers are touched; no stack operations; no calls.

    .text
    .globl atax
    .p2align 4
atax:
    # r11 = n & -4 : end of the vector part for every column loop
    movq    %rsi, %r11
    andq    $-4, %r11

    # rax = 8 * n (bytes per row of A) -- computed once
    movq    %rsi, %rax
    shlq    $3, %rax

    # ------------------------------------------------------------
    # 1. Clear y[0..n-1] (its initial contents are undefined)
    # ------------------------------------------------------------
    vxorpd  %ymm1, %ymm1, %ymm1          # ymm1 = 0.0 x 4

    xorq    %r10, %r10                   # j = 0
.Lzero_vec:
    cmpq    %r11, %r10                   # j < (n & -4) ?
    jae     .Lzero_scalar
    vmovupd %ymm1, (%r8,%r10,8)          # y[j..j+3] = 0
    addq    $4, %r10
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %rsi, %r10                   # j < n ?
    jae     .Lrow_loop
    vmovsd  %xmm1, (%r8,%r10,8)          # y[j] = 0.0
    incq    %r10
    jmp     .Lzero_scalar

    # ------------------------------------------------------------
    # 2. Main row loop: for i = 0 .. m-1
    # ------------------------------------------------------------
.Lrow_loop:
    # ---- 2a. tmp[i] = sum_j A[i][j] * x[j] ---------------------
    vxorpd  %ymm0, %ymm0, %ymm0          # 4 partial sums = 0
    xorq    %r10, %r10                   # j = 0
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2         # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3         # x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_reduce:
    # reduce 4 lanes to 1 scalar (order differs only in rounding)
    vextractf128 $1, %ymm0, %xmm2        # upper two lanes
    vaddpd  %xmm2, %xmm0, %xmm0          # lanes 0..1 hold paired sums
    vpermilpd $1, %xmm0, %xmm2           # bring lane 1 into lane 0
    vaddsd  %xmm2, %xmm0, %xmm0          # scalar sum
.Ldot_scalar:
    cmpq    %rsi, %r10                   # scalar tail: j < n ?
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2         # A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2  # * x[j]
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm0, (%r9)                 # tmp[i] = s
    vbroadcastsd (%r9), %ymm4            # ymm4 = s x 4

    # ---- 2c. y[j] += A[i][j] * tmp[i] --------------------------
    xorq    %r10, %r10                   # j = 0
.Ly_vec:
    cmpq    %r11, %r10
    jae     .Ly_scalar
    vmovupd (%rdx,%r10,8), %ymm2         # A[i][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2          # * s
    vaddpd  (%r8,%r10,8), %ymm2, %ymm2   # + y[j..j+3]
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vec
.Ly_scalar:
    cmpq    %rsi, %r10                   # scalar tail: j < n ?
    jae     .Lnext_row
    vmovsd  (%rdx,%r10,8), %xmm2         # A[i][j]
    vmulsd  %xmm4, %xmm2, %xmm2          # * s (low lane of ymm4 is s)
    vaddsd  (%r8,%r10,8), %xmm2, %xmm2   # + y[j]
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Ly_scalar

    # ---- 2d. advance to next row -------------------------------
.Lnext_row:
    addq    %rax, %rdx                   # A row pointer += 8*n
    addq    $8, %r9                      # tmp pointer += 8
    decq    %rdi                         # --m
    jnz     .Lrow_loop

    vzeroupper
    ret
