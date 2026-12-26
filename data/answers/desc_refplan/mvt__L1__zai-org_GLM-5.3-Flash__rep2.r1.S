# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# computes, in a single pass over the rows of A:
#   x1[i] += sum_j A[i][j]   * y_1[j]     for every row i
#   x2[j] += A[i][j] * y_2[i]             for every row i, every column j
#
# System V ABI: n -> rdi, x1 -> rsi, x2 -> rdx, y_1 -> rcx,
#               y_2 -> r8, A -> r9
#
# Register usage:
#   %rdi : n (loop bound, kept for the whole routine)
#   %rsi : x1 base pointer
#   %rdx : x2 base pointer
#   %rcx : y_1 base pointer
#   %r8  : y_2 base pointer
#   %r9  : pointer to the current row of A, advanced by 8*n each row
#   %r10 : row index i
#   %r11 : column index j
#   %rax : n & ~3, the vector-loop bound (multiple of 4)
#   %ymm2 : accumulator for the row i / y_1 dot product (4 lanes)
#   %ymm3 : y_2[i] broadcast
#   %ymm0, %ymm1, %ymm5 : temporaries
#   %xmm0 : scalar dot-product sum, %xmm4 : y_2[i] scalar

    .text
    .globl mvt
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # vector loop bound: n rounded down to multiple of 4
    xorq    %r10, %r10              # i = 0

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2                # zero accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3           # ymm3 = y_2[i] (all lanes)
    xorq    %r11, %r11                         # j = 0

.Lvec:
    cmpq    %rax, %r11
    jae     .Lreduce                # no full 4-wide block left

    vmovupd (%r9,%r11,8), %ymm0                # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1               # y_1[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2                # acc += A * y_1

    vmulpd  %ymm3, %ymm0, %ymm5                # A[i][j..j+3] * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm0               # x2[j..j+3]
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11,8)               # x2[j..j+3] += A * y_2[i]

    addq    $4, %r11
    jmp     .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm1              # xmm1 = lanes 2,3
    vaddpd  %xmm2, %xmm1, %xmm1                # [l0+l2, l1+l3]
    vhaddpd %xmm1, %xmm1, %xmm1                # lane0 = total sum
    movsd   %xmm1, %xmm0                       # xmm0 = row dot product

    movsd   (%r8,%r10,8), %xmm4                # xmm4 = y_2[i] scalar

.Lscalar:
    cmpq    %rdi, %r11                         # tail: while j < n
    jae     .Ldone

    movsd   (%r9,%r11,8), %xmm1                # A[i][j]
    movsd   (%rcx,%r11,8), %xmm2               # y_1[j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0                       # sum += A[i][j]*y_1[j]

    movsd   %xmm4, %xmm2                       # y_2[i]
    mulsd   %xmm1, %xmm2                       # A[i][j]*y_2[i]
    addsd   (%rdx,%r11,8), %xmm2               # + x2[j]
    movsd   %xmm2, (%rdx,%r11,8)               # x2[j] += A[i][j]*y_2[i]

    incq    %r11
    jmp     .Lscalar

.Ldone:
    # x1[i] += row dot product (reads the current x1[i] value)
    addsd   (%rsi,%r10,8), %xmm0
    movsd   %xmm0, (%rsi,%r10,8)

    # advance to next row of A: r9 += 8*n
    leaq    (%r9,%rdi,8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Louter

    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
