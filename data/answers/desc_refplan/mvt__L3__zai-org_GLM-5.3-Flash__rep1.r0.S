# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i][j] * y_1[j]      (row dot product, added to x1[i])
#   x2[j] += sum_i A[i][j] * y_2[i]      (A transposed times y_2)
#
# Register usage (System V ABI, all caller-saved):
#   rdi = n (unchanged)
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = pointer to current row of A; advances by 8*n bytes per row
#   r10 = row index i
#   r11 = column index j
#   rax = largest multiple of 4 that is <= n (vector loop bound)
#   ymm2 = dot-product accumulator for x1
#   ymm3 = y_2[i] broadcast
#   ymm0, ymm4, ymm5 = temporaries

    .text
    .globl mvt
    .type   mvt, @function
mvt:
    # rax = n & -4  (vector part handles columns in groups of 4)
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    vxorps  %ymm2, %ymm2, %ymm2     # accumulator for x1[i] = 0
    vbroadcastsd %ymm3, (%r8,%r10,8) # ymm3 = y_2[i] in all lanes (AVX1 mem form)
    xorl    %r11d, %r11d            # j = 0

    # ---- vector part: j from 0 to rax in steps of 4 ----
.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovupd (%r9,%r11,8), %ymm0     # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm0, %ymm4   # A[i][j..j+3] * y_1[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2     # accumulate row dot product
    vmulpd  %ymm3, %ymm0, %ymm5     # A[i][j..j+3] * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5   # += x2[j..j+3]
    vmovupd %ymm5, (%rdx,%r11,8)    # store x2[j..j+3]
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # ---- reduce ymm2 (4 lanes) to a scalar in xmm0 ----
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = (s2, s3)
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = (s0+s2, s1+s3)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 low = s0+s1+s2+s3

    # ---- scalar tail: j from rax to n ----
.Ltail_loop:
    cmpq    %rdi, %r11
    jae     .Ltail_done
    vmovsd  (%r9,%r11,8), %xmm4     # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5   # A[i][j] * y_1[j]
    vaddsd  %xmm5, %xmm0, %xmm0     # add into row sum
    vmulsd  %xmm3, %xmm4, %xmm5     # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5   # += x2[j]
    vmovsd  %xmm5, (%rdx,%r11,8)    # store x2[j]
    incq    %r11
    jmp     .Ltail_loop

.Ltail_done:
    # ---- x1[i] = x1[i] + row sum ----
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    # advance row pointer by 8*n bytes and next row
    leaq    (%r9,%rdi,8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
.Lend_mvt:
    .size   mvt, .Lend_mvt - mvt
