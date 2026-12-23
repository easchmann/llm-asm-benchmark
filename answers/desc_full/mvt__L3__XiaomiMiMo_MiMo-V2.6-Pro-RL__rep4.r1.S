# ---------------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A);
#
# A is row-major n x n: A[i*n + j].  The function computes
#
#     x1[i] += sum_j A[i][j] * y_1[j]      for i = 0 .. n-1
#     x2[j] += sum_i A[i][j] * y_2[i]      for j = 0 .. n-1
#
# Single pass over the rows of A (A is read exactly once):
#   for each row i
#     * dot(row_i, y_1) is accumulated and added to x1[i]
#     * row_i * y_2[i] is accumulated into x2
#
# Register usage:
#   rdi = n (entry)          rbx = rows remaining
#   r13 = n (row length)     r12 = row stride in bytes = 8*n
#   rsi = x1 (advances 8 bytes per row)
#   rdx = x2 (FIXED base; the inner offset r10 selects element j)
#   rcx = y_1 (FIXED base; the inner offset r10 selects element j)
#   r8  = y_2 (advances 8 bytes per row)
#   r9  = A   (advances one row per iteration)
#   r10 = byte offset inside the current row
#   rax = elements left to process inside the current row
#
#   ymm13        = y_2[i] broadcast
#   ymm11, ymm12 = accumulators for dot(row_i, y_1)
#   xmm10        = accumulator for scalar tail of the dot product
# ---------------------------------------------------------------------------

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        testq   %rdi, %rdi
        jle     .Lret                   # nothing to do for n <= 0

        movq    %rdi, %rbx              # rows remaining
        movq    %rdi, %r13              # row length in elements
        leaq    (,%rdi,8), %r12         # row stride in bytes = 8*n

        .align  16
# ------------------------------ row loop ----------------------------------
.Lrow:
        xorl    %r10d, %r10d            # byte offset inside the row = 0

        vxorpd  %ymm11, %ymm11, %ymm11  # clear dot-product accumulators
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %xmm10, %xmm10, %xmm10  # clear scalar tail accumulator

        vbroadcastsd (%r8), %ymm13      # ymm13 = y_2[i]

        movq    %r13, %rax              # elements left in this row

        cmpq    $8, %rax
        jb      .Ltail4

        .align  16
# ------------------------ 8 elements (64 bytes) ---------------------------
.Lloop8:
        vmovupd   (%r9,%r10), %ymm0     # A[i][j..j+3]
        vmovupd 32(%r9,%r10), %ymm1     # A[i][j+4..j+7]
        vmovupd   (%rcx,%r10), %ymm2    # y_1[j..j+3]
        vmovupd 32(%rcx,%r10), %ymm3    # y_1[j+4..j+7]

        vmulpd  %ymm2, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm11, %ymm11
        vmulpd  %ymm3, %ymm1, %ymm5
        vaddpd  %ymm5, %ymm12, %ymm12

        # x2[j..j+7] += A[i][j..j+7] * y_2[i]   (x2 base stays fixed)
        vmulpd    %ymm13, %ymm0, %ymm6
        vaddpd    (%rdx,%r10), %ymm6, %ymm7
        vmovupd   %ymm7,   (%rdx,%r10)

        vmulpd  %ymm13, %ymm1, %ymm6
        vaddpd   32(%rdx,%r10), %ymm6, %ymm7
        vmovupd  %ymm7, 32(%rdx,%r10)

        addq    $64, %r10
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lloop8

# ------------------------ 4 elements (32 bytes) ---------------------------
.Ltail4:
        cmpq    $4, %rax
        jb      .Ltail1

        vmovupd   (%r9,%r10), %ymm0
        vmovupd   (%rcx,%r10), %ymm2

        vmulpd  %ymm2, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm11, %ymm11

        vmulpd  %ymm13, %ymm0, %ymm3
        vaddpd  (%rdx,%r10), %ymm3, %ymm4
        vmovupd %ymm4, (%rdx,%r10)

        addq    $32, %r10
        subq    $4, %rax

# ------------------------ 1..3 remaining elements -------------------------
.Ltail1:
        testq   %rax, %rax
        jz      .Lreduce

        .align  16
.Lsloop:
        movsd   (%r9,%r10), %xmm0       # a = A[i][j]
        movapd  %xmm0, %xmm2
        mulsd   (%rcx,%r10), %xmm0      # a * y_1[j]
        addsd   %xmm0, %xmm10
        mulsd   %xmm13, %xmm2           # a * y_2[i]   (low lane = y_2[i])
        addsd   (%rdx,%r10), %xmm2      # x2[j] += ...
        movsd   %xmm2, (%rdx,%r10)
        addq    $8, %r10
        decq    %rax
        jnz     .Lsloop

# ------------- horizontal reduction and x1[i] update ----------------------
.Lreduce:
        vextractf128 $1, %ymm11, %xmm0  # high halves
        vaddpd  %xmm11, %xmm0, %xmm0    # 2-wide partial sums of acc 1
        vextractf128 $1, %ymm12, %xmm1
        vaddpd  %xmm12, %xmm1, %xmm1    # 2-wide partial sums of acc 2
        vaddpd  %xmm1, %xmm0, %xmm0     # 4 partial sums in two lanes
        vpermilpd $1, %xmm0, %xmm1      # swap the two lanes
        vaddsd  %xmm1, %xmm0, %xmm0     # full dot product of the row
        vaddsd  %xmm10, %xmm0, %xmm0    # + scalar tail
        vaddsd  (%rsi), %xmm0, %xmm1    # x1[i] += dot
        vmovsd  %xmm1, (%rsi)

        addq    $8, %rsi                # next x1 element
        addq    $8, %r8                 # next y_2 element
        addq    %r12, %r9               # next row of A
        decq    %rbx
        jnz     .Lrow

        vzeroupper
.Lret:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
