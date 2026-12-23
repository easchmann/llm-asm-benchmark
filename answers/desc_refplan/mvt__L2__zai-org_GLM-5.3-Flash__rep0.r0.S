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
#  - vector part handles j in blocks of 4 (AVX, 256-bit), scalar part
#    handles the tail (n % 4 columns) and the n < 4 case.

    .text
    .globl mvt
mvt:
    # rax = n & ~3  -> number of columns handled by the vector loop
    mov     rax, rdi
    and     rax, -4

    xor     r10d, r10d              # r10 = row index i

.Lrow_loop:
    # ---- per-row setup ----
    vxorps  ymm2, ymm2, ymm2        # ymm2 = dot-product accumulator (row i * y_1)
    vmovsd  xmm3, qword ptr [r8 + r10*8]   # y_2[i]
    vbroadcastsd ymm3, xmm3         # ymm3 = y_2[i] in all lanes

    # ---- vector part: j = 0, 4, 8, ... < rax ----
    xor     r11d, r11d              # r11 = column index j
.Lvec_loop:
    vmovupd ymm0, [r9 + r11*8]          # ymm0 = A[i][j..j+3]
    vmulpd  ymm1, ymm0, [rcx + r11*8]   # A[i][j..j+3] * y_1[j..j+3]
    vaddpd  ymm2, ymm2, ymm1            # acc += ...
    vmulpd  ymm1, ymm0, ymm3            # A[i][j..j+3] * y_2[i]
    vaddpd  ymm1, ymm1, [rdx + r11*8]   # x2[j..j+3] += ...
    vmovupd [rdx + r11*8], ymm1
    add     r11, 4
    cmp     r11, rax
    jb      .Lvec_loop

    # ---- reduce ymm2 (four lanes) to a scalar in xmm0 lane 0 ----
    vextractf128 xmm1, ymm2, 1          # xmm1 = [s2, s3]
    vaddpd  xmm0, xmm1, xmm2            # xmm0 = [s0+s2, s1+s3]
    vhaddpd xmm0, xmm0, xmm0            # xmm0 lane0 = s0+s1+s2+s3

    # ---- scalar part: j = rax .. n-1 (also covers n < 4) ----
    mov     r11, rax
.Lscal_loop:
    cmp     r11, rdi
    jae     .Lstore
    vmovsd  xmm2, qword ptr [rcx + r11*8]      # y_1[j]
    vmulsd  xmm2, xmm2, qword ptr [r9 + r11*8] # A[i][j] * y_1[j]
    vaddsd  xmm0, xmm0, xmm2                   # sum += ...
    vmulsd  xmm2, xmm3, qword ptr [r9 + r11*8] # A[i][j] * y_2[i]
    vaddsd  xmm2, xmm2, qword ptr [rdx + r11*8]# x2[j] += ...
    vmovsd  qword ptr [rdx + r11*8], xmm2
    inc     r11
    jmp     .Lscal_loop

    # ---- x1[i] += sum; advance row pointer ----
.Lstore:
    vaddsd  xmm0, xmm0, qword ptr [rsi + r10*8]
    vmovsd  qword ptr [rsi + r10*8], xmm0
    lea     r9, [r9 + rdi*8]        # next row of A (+ 8*n bytes)
    inc     r10
    cmp     r10, rdi
    jb      .Lrow_loop

    vzeroupper
    ret
