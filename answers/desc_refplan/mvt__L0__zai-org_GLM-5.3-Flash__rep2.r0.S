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
#  - y1 contributions are accumulated as a 4-lane dot product and reduced,
#    x2 gets axpy-style updates directly.
#
# System V: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
# Uses only caller-saved registers.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    # rax = n & -4 : number of columns handled by the vector loop
    mov     rax, rdi
    and     rax, -4

    xor     r10d, r10d              # r10 = i = 0

row_loop:
    # reset accumulator for x1 dot product
    vxorpd  ymm2, ymm2, ymm2
    # zero scalar-tail accumulator for x1
    vxorps  xmm4, xmm4, xmm4
    # ymm3 = broadcast of y_2[i]
    vbroadcastsd ymm3, qword ptr [r8 + r10*8]

    xor     r11d, r11d              # r11 = j = 0
vloop:
    cmp     r11, rax
    jge     vtail
    # dot product part: ymm2 += A[i][j..j+3] * y_1[j..j+3]
    vmovupd ymm0, [r9 + r11*8]
    vmulpd  ymm0, ymm0, [rcx + r11*8]
    vaddpd  ymm2, ymm2, ymm0
    # axpy part: x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  ymm5, ymm3, [r9 + r11*8]
    vaddpd  ymm1, ymm5, [rdx + r11*8]
    vmovupd [rdx + r11*8], ymm1
    add     r11, 4
    jmp     vloop

vtail:
    mov     r11, rax                # j = n & -4, handle remaining columns
tail_loop:
    cmp     r11, rdi
    jge     tail_done
    vmovsd  xmm0, [r9 + r11*8]      # a = A[i][j]
    # x2[j] += a * y_2[i]
    vmulsd  xmm5, xmm0, xmm3
    vaddsd  xmm5, xmm5, [rdx + r11*8]
    vmovsd  [rdx + r11*8], xmm5
    # accumulate a * y_1[j] into scalar dot product
    vmulsd  xmm0, xmm0, [rcx + r11*8]
    vaddsd  xmm4, xmm4, xmm0
    add     r11, 1
    jmp     tail_loop

tail_done:
    # reduce 4-lane dot product in ymm2 to a scalar in xmm1 low lane:
    #   hi128 = [a2, a3]; add to lo128 = [a0, a1] -> [a0+a2, a1+a3];
    #   single vhaddpd sums the two -> (a1+a3)+(a0+a2)
    vextractf128 xmm1, ymm2, $1
    vaddpd  xmm1, xmm1, xmm2
    vhaddpd xmm1, xmm1, xmm1
    # add scalar-tail contributions
    vaddsd  xmm1, xmm1, xmm4
    # x1[i] += total
    vmovsd  xmm0, [rsi + r10*8]
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [rsi + r10*8], xmm0

    # advance row pointer by 8*n bytes
    lea     r9, [r9 + rdi*8]
    add     r10, 1
    cmp     r10, rdi
    jl      row_loop

    vzeroupper
    ret

    .size   mvt, .-mvt
