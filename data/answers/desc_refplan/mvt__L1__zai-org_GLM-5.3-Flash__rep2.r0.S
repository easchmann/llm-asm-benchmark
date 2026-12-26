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
#   rdi : n (loop bound, kept for the whole routine)
#   rsi : x1 base pointer
#   rdx : x2 base pointer
#   rcx : y_1 base pointer
#   r8  : y_2 base pointer
#   r9  : pointer to the current row of A, advanced by 8*n each row
#   r10 : row index i
#   r11 : column index j
#   rax : n & ~3, the vector-loop bound (multiple of 4)
#   ymm2 : accumulator for the row i / y_1 dot product (4 lanes)
#   ymm3 : y_2[i] broadcast
#   ymm0, ymm1, ymm5 : temporaries
#   xmm0 : scalar dot-product sum, xmm4 : y_2[i] scalar

    .text
    .globl mvt
mvt:
    mov     rax, rdi                # rax = n & ~3 (vector loop bound)
    and     rax, -4
    xor     r10, r10                # i = 0

.Louter:
    # ---- start row i ----
    vxorpd  ymm2, ymm2, ymm2                       # zero accumulator
    vbroadcastsd ymm3, qword ptr [r8 + r10*8]      # ymm3 = y_2[i] (all lanes)
    xor     r11, r11                               # j = 0

.Lvec:
    cmp     r11, rax
    jae     .Lreduce                               # no full 4-wide block left

    vmovupd ymm0, [r9 + r11*8]                     # A[i][j..j+3]
    vmovupd ymm1, [rcx + r11*8]                    # y_1[j..j+3]
    vmulpd  ymm1, ymm1, ymm0
    vaddpd  ymm2, ymm2, ymm1                       # acc += A * y_1

    vmulpd  ymm5, ymm0, ymm3                       # A[i][j..j+3] * y_2[i]
    vmovupd ymm0, [rdx + r11*8]                    # x2[j..j+3]
    vaddpd  ymm0, ymm0, ymm5
    vmovupd [rdx + r11*8], ymm0                    # x2[j..j+3] += A * y_2[i]

    add     r11, 4
    jmp     .Lvec

.Lreduce:
    # reduce the 4 double lanes of ymm2 to a single scalar
    vextractf128 xmm1, ymm2, $1                    # xmm1 = lanes 2,3
    vaddpd  xmm1, xmm1, xmm2                       # [l0+l2, l1+l3]
    vhaddpd xmm1, xmm1, xmm1                       # lane0 = total sum
    movsd   xmm0, xmm1                             # xmm0 = row dot product

    movsd   xmm4, [r8 + r10*8]                     # xmm4 = y_2[i] scalar

.Lscalar:
    cmp     r11, rdi                               # tail: while j < n
    jae     .Ldone

    movsd   xmm1, [r9 + r11*8]                     # A[i][j]
    movsd   xmm2, [rcx + r11*8]                    # y_1[j]
    mulsd   xmm2, xmm1
    addsd   xmm0, xmm2                             # sum += A[i][j]*y_1[j]

    movsd   xmm2, xmm4                             # y_2[i]
    mulsd   xmm2, xmm1                             # A[i][j]*y_2[i]
    addsd   xmm2, [rdx + r11*8]                    # + x2[j]
    movsd   [rdx + r11*8], xmm2                    # x2[j] += A[i][j]*y_2[i]

    inc     r11
    jmp     .Lscalar

.Ldone:
    # x1[i] += row dot product (reads the initial x1[i] value)
    addsd   xmm0, [rsi + r10*8]
    movsd   [rsi + r10*8], xmm0

    # advance to next row of A: r9 += 8*n
    lea     r9, [r9 + rdi*8]
    inc     r10
    cmp     r10, rdi
    jb      .Louter

    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
