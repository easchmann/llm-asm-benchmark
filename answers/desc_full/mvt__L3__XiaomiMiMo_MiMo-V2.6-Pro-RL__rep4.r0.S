# ---------------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A);
#
# Computes (A is row-major, element (i,j) is A[i*n + j]):
#
#     x1[i] += sum_j A[i][j] * y_1[j]      for i = 0 .. n-1
#     x2[j] += sum_i A[i][j] * y_2[i]      for j = 0 .. n-1
#
# Strategy: a single pass over the rows of A.  For each row i
#   * the dot product of that row with y_1 is accumulated and added to x1[i]
#   * the row itself, scaled by y_2[i], is added to x2
# so A is read only once and is never re-read.  The inner work is done with
# 256-bit AVX instructions (4 doubles per register), with a 4-wide and a
# scalar clean-up for rows whose length is not a multiple of 8.
#
# Register usage:
#   rdi = n (used at entry only)      rcx = base of y_1 (fixed)
#   rsi = x1 pointer (advancing)      r8  = y_2 pointer (advancing)
#   rdx = x2 pointer (advancing)      r9  = A pointer (advancing)
#   rbx = 8*n, size of one row in bytes (callee saved)
#   r11 = rows left to process        r10 = byte offset inside current row
#   rax = inner loop counter
#
#   ymm11           = y_2[i] broadcast over the row
#   ymm12, ymm13    = accumulators for dot( A row i , y_1 )
#   xmm9            = accumulator for the scalar tail elements
#   ymm0..5, xmm6..7  = scratch
# ---------------------------------------------------------------------------

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx

        testq   %rdi, %rdi              # n == 0 -> nothing to do
        jz      .Lret

        leaq    (,%rdi,8), %rbx         # rbx = 8*n = bytes per row of A
        movq    %rdi, %r11              # rows remaining

# ----------------------------- row loop ------------------------------------
.Lrow:
        xorl    %r10d, %r10d            # byte offset inside the row = 0
        vxorpd  %ymm12, %ymm12, %ymm12  # clear the dot-product accumulators
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %xmm9, %xmm9, %xmm9     # clear the scalar tail accumulator
        vbroadcastsd (%r8), %ymm11      # ymm11 = y_2[i]

        movq    %rbx, %rax
        shrq    $6, %rax                # number of 8-element chunks = n / 8
        testq   %rax, %rax
        jz      .Ltail4

        .align  16
# ----------------------- 8 elements (64 bytes) per iteration ---------------
.Lloop8:
        vmovupd (%r9,%r10), %ymm0       # A[i][j..j+3]
        vmovupd 32(%r9,%r10), %ymm1     # A[i][j+4..j+7]
        vmovupd (%rcx,%r10), %ymm2      # y_1[j..j+3]
        vmovupd 32(%rcx,%r10), %ymm3    # y_1[j+4..j+7]

        # dot product accumulation
        vmulpd  %ymm2, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm12, %ymm12
        vmulpd  %ymm3, %ymm1, %ymm5
        vaddpd  %ymm5, %ymm13, %ymm13

        # x2[j..j+7] += A[i][j..j+7] * y_2[i]
        vmovupd (%rdx,%r10), %ymm4
        vmulpd  %ymm11, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%r10)

        vmovupd 32(%rdx,%r10), %ymm5
        vmulpd  %ymm11, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        vmovupd %ymm5, 32(%rdx,%r10)

        addq    $64, %r10
        decq    %rax
        jnz     .Lloop8

# --------------------------- 4 elements (32 bytes) --------------------------
.Ltail4:
        movq    %rbx, %rax
        andq    $56, %rax               # bytes left in this row = 8*(n mod 8)
        cmpq    $32, %rax
        jb      .Ltail_sc

        vmovupd (%r9,%r10), %ymm0
        vmovupd (%rcx,%r10), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm12, %ymm12
        vmovupd (%rdx,%r10), %ymm4
        vmulpd  %ymm11, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%r10)

        addq    $32, %r10
        subq    $32, %rax

# --------------------------- 1..3 remaining elements ------------------------
.Ltail_sc:
        testq   %rax, %rax
        jz      .Lrow_end

        .align  16
.Lsloop:
        movsd   (%r9,%r10), %xmm0       # a = A[i][j]
        movapd  %xmm0, %xmm1
        mulsd   (%rcx,%r10), %xmm0      # a * y_1[j]
        addsd   %xmm0, %xmm9            # scalar accumulator
        mulsd   %xmm11, %xmm1           # a * y_2[i]
        addsd   (%rdx,%r10), %xmm1      # x2[j] += ...
        movsd   %xmm1, (%rdx,%r10)
        addq    $8, %r10
        subq    $8, %rax
        jnz     .Lsloop

# ----------------- horizontal reduction and x1[i] update -------------------
.Lrow_end:
        vextractf128 $1, %ymm12, %xmm6
        vaddpd  %xmm6, %xmm12, %xmm6    # 2-wide partial sums
        vextractf128 $1, %ymm13, %xmm7
        vaddpd  %xmm7, %xmm13, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6     # four partial sums in two lanes
        vpermilpd $1, %xmm6, %xmm7      # swap the two lanes
        vaddsd  %xmm7, %xmm6, %xmm6     # dot product of the row
        vaddsd  %xmm9, %xmm6, %xmm6     # plus scalar tail
        vaddsd  (%rsi), %xmm6, %xmm6    # x1[i] += ...
        vmovsd  %xmm6, (%rsi)

        addq    $8, %rsi                # next x1 element
        addq    %rbx, %rdx              # next x2 base
        addq    %rbx, %r9               # next row of A
        addq    $8, %r8                 # next y_2 element
        decq    %r11
        jnz     .Lrow

        vzeroupper
.Lret:
        popq    %rbx
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
