# ---------------------------------------------------------------------------
# atax.S
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
#   y[:] = 0
#   for i in 0..m-1:
#       tmp[i] = sum_j A[i][j] * x[j]
#       y[j]  += A[i][j] * tmp[i]        for all j
#
# System V AMD64: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# GNU as, AT&T syntax. Uses SSE2 + AVX/AVX2 only (no AVX-512, no FMA).
# No calls made; only caller-saved registers are used; no stack frame.
#
# Register map (after setup):
#   rdi   = m (outer trip count, read-only)
#   rsi   = VEC_BYTES = 32*floor(n/4)          (end of vector loops)
#   r11   = ROW_BYTES = 8*n                    (row stride / end of tails)
#   rdx   = pointer to current row A[i][:]
#   rcx   = x base (read-only)
#   r8    = y base
#   r9    = &tmp[i]
#   r10   = i
#   rax   = inner byte offset (steps of 32 in vectors, 8 in tails)
#   ymm0  = dot-product accumulator / scalar tmp[i] in xmm0
#   ymm1  = scratch (A values)
#   ymm2  = scratch (x / y values)
#   ymm3  = broadcast tmp[i]
#   ymm4  = zero (for clearing y)
# ---------------------------------------------------------------------------

    .text
    .globl  atax
    .type   atax, @function
atax:
    # ---- derive byte bounds from n (original n not needed afterwards) ----
    movq    %rsi, %r11              # r11 = n
    shlq    $3, %r11                # r11 = 8*n            = ROW_BYTES
    shlq    $3, %rsi                # rsi = 8*n
    andq    $-32, %rsi              # rsi = 32*floor(n/4)  = VEC_BYTES

    # ================= Phase A: y[0..n) = 0 =================
    vxorpd  %ymm4, %ymm4, %ymm4     # ymm4 = 0 (also zeroes xmm4)
    xorl    %eax, %eax              # offset = 0
.Lzero_vec:                         # zero-trip when n < 4
    cmpq    %rsi, %rax
    jae     .Lzero_tail
    vmovupd %ymm4, (%r8,%rax)
    addq    $32, %rax
    jmp     .Lzero_vec
.Lzero_tail:                        # handles n mod 4 elements
    cmpq    %r11, %rax
    jae     .Lzero_done
    vmovsd  %xmm4, (%r8,%rax)
    addq    $8, %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ================= outer loop over rows =================
    xorl    %r10d, %r10d            # i = 0
.Lrow_loop:
    cmpq    %rdi, %r10              # i >= m ?
    jae     .Ldone

    # ------------- Phase C: tmp[i] = dot(A[i][:], x) -------------
    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator = 0
    xorl    %eax, %eax
.Ldot_vec:                          # zero-trip when n < 4
    cmpq    %rsi, %rax
    jae     .Ldot_reduce
    vmovupd (%rdx,%rax), %ymm1      # A[i][j..j+3]
    vmovupd (%rcx,%rax), %ymm2      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .Ldot_vec
.Ldot_reduce:                       # fold ymm0 into scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # lane0+lane2, lane1+lane3
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 lane0 = old lane1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 lane0 = full sum so far
.Ldot_tail:                         # scalar remainder (n mod 4 elements)
    cmpq    %r11, %rax
    jae     .Ldot_store
    vmovsd  (%rdx,%rax), %xmm1      # A[i][j]
    vmulsd  (%rcx,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .Ldot_tail
.Ldot_store:
    vmovsd  %xmm0, (%r9)            # tmp[i] = result

    # ------------- Phase D: y[j] += A[i][j] * tmp[i] -------------
    vbroadcastsd %xmm0, %ymm3       # ymm3 = (tmp[i]) x4   [AVX2 reg form]
    xorl    %eax, %eax
.Lupd_vec:                          # zero-trip when n < 4
    cmpq    %rsi, %rax
    jae     .Lupd_tail
    vmovupd (%rdx,%rax), %ymm1      # A[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1     # * tmp[i]
    vmovupd (%r8,%rax), %ymm2       # y[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax)       # store back
    addq    $32, %rax
    jmp     .Lupd_vec
.Lupd_tail:                         # scalar remainder
    cmpq    %r11, %rax
    jae     .Lrow_next
    vmovsd  (%rdx,%rax), %xmm1      # A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1     # * tmp[i]
    vaddsd  (%r8,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax)
    addq    $8, %rax
    jmp     .Lupd_tail

.Lrow_next:
    addq    %r11, %rdx              # advance to next row of A
    addq    $8, %r9                 # advance to tmp[i+1]
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalty
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
