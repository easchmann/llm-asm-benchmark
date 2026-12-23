# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n+j]   * y_1[j]     (row dot products)
#   x2[i] += sum_j A[j*n+i]   * y_2[j]     (column dot products)
#
# The x2 computation is restructured to run over rows of A: for every row r,
# x2[i] += A[r*n+i] * y_2[r] for all i (AXPY form). The set of accumulated
# terms is identical to the original loop ordering, so both updates are done
# in a single pass over A.
#
# Registers (System V inputs):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
# Internal:
#   r9  = pointer to current row of A (advances by 8*n bytes per row)
#   r10 = row index i
#   r11 = column index j
#   rax = n & ~3 (vector columns bound)
#   ymm2 = x1-row accumulator, ymm3 = broadcast y_2[i], xmm0/ymm4/ymm5 temps
#   NOTE: xmm3 (low half of ymm3) must survive the reduction step because the
#   scalar tail loop still needs the broadcast y_2[i]; the reduction therefore
#   uses xmm0 instead.

.text
.globl mvt
mvt:
    movq    %rdi, %rax              # rax = n
    andq    $-4, %rax               # rax = n & ~3 (largest multiple of 4 <= n)
    xorq    %r10, %r10              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Ldone

    # --- per-row setup ---
    vxorpd  %ymm2, %ymm2, %ymm2    # accumulator for x1[i] = 0
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] in all lanes
    xorl    %r11d, %r11d            # j = 0

    # --- vector loop: while j < (n & ~3), step 4 ---
.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lreduce

    vmovupd (%r9,%r11,8), %ymm4          # ymm4 = A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5  # ymm5 = A * y_1[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2          # acc += A * y_1
    vmulpd  %ymm3, %ymm4, %ymm5          # ymm5 = A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5  # ymm5 = A * y_2[i] + x2[j..j+3]
    vmovupd %ymm5, (%rdx,%r11,8)         # store x2[j..j+3]
    addq    $4, %r11
    jmp     .Lvec_loop

    # --- reduce the 4 lane partial sums of ymm2 to one double ---
    # (uses xmm0; ymm3 must be preserved for the scalar tail loop)
.Lreduce:
    vextractf128 $1, %ymm2, %xmm0        # xmm0 = (p2, p3)
    vaddpd  %xmm0, %xmm2, %xmm2          # xmm2 = (p0+p2, p1+p3)
    vhaddpd %xmm2, %xmm2, %xmm2          # xmm2 lane0 = (p0+p2)+(p1+p3)

    # --- scalar tail loop: while j < n ---
.Ltail_loop:
    cmpq    %rdi, %r11
    jae     .Lstore_x1

    vmovsd  (%r9,%r11,8), %xmm4          # xmm4 = A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5  # xmm5 = A[i][j] * y_1[j]
    vaddsd  %xmm5, %xmm2, %xmm2          # acc += ...
    vmulsd  %xmm3, %xmm4, %xmm5          # xmm5 = A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5  # xmm5 = ... + x2[j]
    vmovsd  %xmm5, (%rdx,%r11,8)         # store x2[j]
    incq    %r11
    jmp     .Ltail_loop

    # --- x1[i] += accumulated sum ---
.Lstore_x1:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2  # x1[i] + sum
    vmovsd  %xmm2, (%rsi,%r10,8)         # store x1[i]

    # advance row pointer: A += n (doubles), i += 1
    leaq    (%r9,%rdi,8), %r9
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
