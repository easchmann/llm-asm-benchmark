# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j] * y_1[j]
# x2[j] += A[i][j] * y_2[i]        (for all i, j: A^T times y_2 added to x2)
#
# Registers at entry (System V):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Internals:
#   r9  = pointer to current row of A (advances by 8*n bytes per row)
#   r10 = row index i
#   r11 = column index j
#   rax = n & -4   (number of columns handled by the vector part)
#   ymm2 = dot-product accumulator (4 lanes)
#   ymm3 = y_2[i] broadcast
#   ymm0, ymm1, xmm1, xmm4 = temporaries

    .text
    .globl mvt
    .type  mvt, @function
    .p2align 4
mvt:
    mov     %rdi, %rax
    and     $-4, %rax               # rax = n & -4 (vector limit)
    xor     %r10, %r10              # i = 0

.Lrow_loop:
    vxorps  %ymm2, %ymm2, %ymm2     # clear dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3   # ymm3 = y_2[i] in all lanes

    xor     %r11, %r11              # j = 0

.Lvec_loop:
    cmp     %rax, %r11
    jae     .Lreduce
    vmovupd (%r9,%r11,8), %ymm0     # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1    # y_1[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2     # accumulate A*y_1 into the dot product
    vmovupd (%rdx,%r11,8), %ymm1    # x2[j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0     # A[i][j..j+3] * y_2[i]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)    # x2[j..j+3] += A[i][j..j+3]*y_2[i]
    add     $4, %r11
    jmp     .Lvec_loop

.Lreduce:
    # Reduce the four lanes of ymm2 to a scalar in xmm0.
    # (Do NOT use the naive "hadd twice with identical source operands":
    # after the first vhaddpd lanes 0 and 1 are equal, so a second one
    # would double them. Extract-and-add instead gives lane0 = a0+a2,
    # lane1 = a1+a3, and a single horizontal add folds them correctly.)
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm0     # lane0 = a0+a2, lane1 = a1+a3
    vhaddpd %xmm0, %xmm0, %xmm0     # low sd = ((a1+a3) + (a0+a2)) = sum

    cmp     %rdi, %r11
    jae     .Lstore_x1

.Ltail_loop:                        # handle columns j = rax .. n-1 scalarly
    vmovsd  (%r9,%r11,8), %xmm1     # A[i][j]
    vmulsd  %xmm3, %xmm1, %xmm4     # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)    # x2[j] += that
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1   # A[i][j] * y_1[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += that
    inc     %r11
    cmp     %rdi, %r11
    jb      .Ltail_loop

.Lstore_x1:
    vmovsd  (%rsi,%r10,8), %xmm1    # x1[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)    # x1[i] += sum

    lea     (%r9,%rdi,8), %r9       # advance A to the next row (8*n bytes)
    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

    .size mvt, .-mvt
