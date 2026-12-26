# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j]  * y_1[j]     (row-wise dot products, A * y_1)
# x2[j] += sum_i A[i][j]  * y_2[i]     (column-wise update,       A^T * y_2)
#
# System V AMD64: n = rdi, x1 = rsi, x2 = rdx, y_1 = rcx, y_2 = r8, A = r9
#
# One pass over A, row by row:
#  - for row i: accumulate dot product of row i with y_1 into ymm2,
#    and update x2[j] += A[i][j] * y_2[i] for all j in the same pass.
#  - vector part handles j in blocks of 4 (AVX, 256-bit) and is skipped
#    entirely when there are fewer than 4 columns (test at loop top);
#  - scalar part handles the tail (n % 4 columns) and the n < 4 case.
#  - All 256-bit memory accesses use vmovupd, so no alignment is assumed.

    .text
    .globl mvt
mvt:
    # rax = n & ~3  -> number of columns handled by the vector loop
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %r10d, %r10d            # r10 = row index i

.Lrow_loop:
    # ---- per-row setup ----
    vxorps  %ymm2, %ymm2, %ymm2     # ymm2 = dot-product accumulator (row i * y_1)
    vmovsd  (%r8,%r10,8), %xmm3     # y_2[i]
    vbroadcastsd %xmm3, %ymm3       # ymm3 = y_2[i] in all lanes

    # ---- vector part: while (j < rax) { ... j += 4 } ----
    xorl    %r11d, %r11d            # r11 = column index j
.Lvec_loop:
    cmpq    %rax, %r11              # test BEFORE the body: for n < 4
    jae     .Lreduce                # (rax == 0) the loop is skipped, so no
                                    # out-of-bounds read of A / write to x2
    vmovupd (%r9,%r11,8), %ymm0     # ymm0 = A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm4    # ymm4 = y_1[j..j+3]
    vmulpd  %ymm4, %ymm0, %ymm4     # A[i][j..j+3] * y_1[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2     # acc += ...
    vmulpd  %ymm3, %ymm0, %ymm4     # A[i][j..j+3] * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5    # ymm5 = x2[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5     # x2[j..j+3] += ...
    vmovupd %ymm5, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .Lvec_loop

    # ---- reduce ymm2 (four lanes) to a scalar in xmm0 lane 0 ----
.Lreduce:
    vextractf128 $1, %ymm2, %xmm1       # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm2, %xmm0         # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0         # xmm0 lane0 = s0+s1+s2+s3

    # ---- scalar part: j = rax .. n-1 (also covers n < 4) ----
    movq    %rax, %r11
.Lscal_loop:
    cmpq    %rdi, %r11
    jae     .Lstore
    vmovsd  (%rcx,%r11,8), %xmm2            # y_1[j]
    vmulsd  (%r9,%r11,8), %xmm2, %xmm2      # A[i][j] * y_1[j]
    vaddsd  %xmm2, %xmm0, %xmm0             # sum += ...
    vmulsd  (%r9,%r11,8), %xmm3, %xmm2      # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm2, %xmm2     # x2[j] += ...
    vmovsd  %xmm2, (%rdx,%r11,8)
    incq    %r11
    jmp     .Lscal_loop

    # ---- x1[i] += sum; advance row pointer ----
.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    leaq    (%r9,%rdi,8), %r9       # next row of A (+ 8*n bytes)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
