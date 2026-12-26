# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j]   * y_1[j]
# x2[i] += sum_j A[j*n+i]   * y_2[j]
#
# The second loop is processed with the transpose trick: while walking
# row i of A, each element A[i][j] contributes A[i][j]*y_2[i] to x2[j].
# After all rows are processed, x2[j] = sum_i A[i*n+j]*y_2[i], which is
# exactly the required result. This keeps the memory access sequential.
#
# System V: n=rdi, x1=rsi, x2=rdx, y_1=rcx, y_2=r8, A=r9
# r9 : pointer to current row of A (advances by 8*n bytes per row)
# r10: row index i
# r11: column index j
# rax: n rounded down to a multiple of 4 (vector trip count)
# ymm2: accumulator for the x1 dot product of the current row
# ymm3: y_2[i] broadcast to all lanes
# ymm4/ymm5: temporaries
# Only caller-saved registers are used.

    .text
    .globl  mvt
    .type   mvt,@function
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & ~3 (vector element count)
    xorl    %r10d, %r10d            # i = 0
    jmp     .Lrow_cond

.Lrow_loop:
    vxorps  %ymm2, %ymm2, %ymm2     # clear dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3    # ymm3 = y_2[i]
    xorl    %r11d, %r11d            # j = 0

.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_end
    vmovupd (%r9,%r11,8), %ymm0     # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1    # y_1[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1     # A * y_1
    vaddpd  %ymm1, %ymm2, %ymm2     # accumulate for x1[i]
    vmulpd  %ymm3, %ymm0, %ymm0     # A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm0, %ymm0 # x2[j..j+3] += ...
    vmovupd %ymm0, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_end:
    # reduce ymm2 to a scalar sum in xmm4 (low lane)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

.Lsc_loop:
    cmpq    %rdi, %r11              # j < n ?
    jae     .Lrow_end
    vmovsd  (%r9,%r11,8), %xmm5     # a = A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm5, %xmm0 # a * y_1[j]
    vaddsd  %xmm0, %xmm4, %xmm4     # sum += ...
    vmulsd  %xmm3, %xmm5, %xmm5     # a * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5 # x2[j] += ...
    vmovsd  %xmm5, (%rdx,%r11,8)
    incq    %r11
    jmp     .Lsc_loop

.Lrow_end:
    vaddsd  (%rsi,%r10,8), %xmm4, %xmm0 # x1[i] += sum
    vmovsd  %xmm0, (%rsi,%r10,8)
    leaq    (%r9,%rdi,8), %r9       # advance row pointer by 8*n bytes
    incq    %r10

.Lrow_cond:
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   mvt, . - mvt
