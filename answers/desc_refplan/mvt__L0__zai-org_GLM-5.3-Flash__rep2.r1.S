# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j]   * y_1[j]
#   x2[j] += A[i*n + j] * y_2[i]   for all i,j  (equivalent to
#          x2[i] += sum_j A[j*n + i] * y_2[j], accumulated row by row)
#
# One pass over A, row i at a time:
#  - vector strip of 4 columns handled with AVX (256-bit),
#  - remaining (n mod 4) columns handled scalar,
#  - y_1 contributions are accumulated as a 4-lane dot product and reduced,
#    x2 gets axpy-style updates directly.
#
# System V: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
# Uses only caller-saved registers.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    # rax = n & -4 : number of columns handled by the vector loop
    mov     %rdi, %rax
    and     $-4, %rax

    xor     %r10d, %r10d            # r10 = i = 0

.Lrow_loop:
    # reset accumulator for x1 dot product
    vxorpd  %ymm2, %ymm2, %ymm2
    # zero scalar-tail accumulator for x1
    vxorps  %xmm4, %xmm4, %xmm4
    # ymm3 = broadcast of y_2[i]
    vbroadcastsd    (%r8,%r10,8), %ymm3

    xor     %r11d, %r11d            # r11 = j = 0
.Lvloop:
    cmp     %rax, %r11
    jge     .Lvtail
    # dot product part: ymm2 += A[i][j..j+3] * y_1[j..j+3]
    vmovupd (%r9,%r11,8), %ymm0
    vmulpd  (%rcx,%r11,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    # axpy part: x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  (%r9,%r11,8), %ymm3, %ymm5
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    add     $4, %r11
    jmp     .Lvloop

.Lvtail:
    mov     %rax, %r11              # j = n & -4, handle remaining columns
.Ltail_loop:
    cmp     %rdi, %r11
    jge     .Ltail_done
    vmovsd  (%r9,%r11,8), %xmm0     # a = A[i][j]
    # x2[j] += a * y_2[i]
    vmulsd  %xmm3, %xmm0, %xmm5
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)
    # accumulate a * y_1[j] into scalar dot product
    vmulsd  (%rcx,%r11,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    add     $1, %r11
    jmp     .Ltail_loop

.Ltail_done:
    # reduce 4-lane dot product in ymm2 to a scalar in xmm1 low lane:
    #   hi128 = [a2, a3]; add to lo128 = [a0, a1] -> [a0+a2, a1+a3];
    #   single vhaddpd sums the two -> (a1+a3)+(a0+a2)
    vextractf128    $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # add scalar-tail contributions
    vaddsd  %xmm4, %xmm1, %xmm1
    # x1[i] += total
    vmovsd  (%rsi,%r10,8), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    # advance row pointer by 8*n bytes
    lea     (%r9,%rdi,8), %r9
    add     $1, %r10
    cmp     %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret

    .size   mvt, .-mvt
