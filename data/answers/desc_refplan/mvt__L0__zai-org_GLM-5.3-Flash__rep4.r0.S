# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# System V AMD64: n -> rdi, x1 -> rsi, x2 -> rdx, y_1 -> rcx, y_2 -> r8, A -> r9
#
# One pass over the rows of A.  For each row i:
#   - vector part (j stepped by 4):  acc += A[i][j..j+3] * y_1[j..j+3]
#                                    x2[j..j+3] += A[i][j..j+3] * y_2[i]
#   - reduce acc and scalar tail:    x1[i] += acc
#                                    x2[j] += A[i][j] * y_2[i]
# This is exactly the requested x2[i] += A[j*n+i] * y_2[j] viewed
# row-major (row r contributes A[r][c]*y_2[r] to x2[c] for every c).

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax              # rax = n & ~3  (multiple-of-4 vector limit)
    andq    $-4, %rax
    xorl    %r10d, %r10d            # r10 = i = 0 (row index)

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = dot-product accumulator (row i * y_1)
    vmovsd  (%r8,%r10,8), %xmm3     # xmm3 = y_2[i]
    vbroadcastsd %xmm3, %ymm3       # broadcast to all lanes of ymm3 (low xmm kept)

    xorl    %r11d, %r11d            # r11 = j = 0 (column index)

.Lvec:
    cmpq    %rax, %r11              # j < n_vec ?
    jae     .Ltail

    vmovupd (%r9,%r11,8), %ymm0     # ymm0 = A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm0, %ymm4   # A * y_1[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2     # acc += ...
    vmulpd  %ymm3, %ymm0, %ymm4     # A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4   # x2[j..j+3] + A*y_2[i]
    vmovupd %ymm4, (%rdx,%r11,8)    # store back to x2

    addq    $4, %r11
    jmp     .Lvec

.Ltail:
    vhaddpd %ymm2, %ymm2, %ymm2     # low  = a0+a1, next = a2+a3
    vhaddpd %ymm2, %ymm2, %ymm2     # xmm2 low = a0+a1+a2+a3 (full dot product)

.Lsc:
    cmpq    %rdi, %r11              # j < n ?
    jae     .LstoreX1

    vmovsd  (%r9,%r11,8), %xmm0     # xmm0 = A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm0, %xmm1   # A[i][j] * y_1[j]
    vaddsd  %xmm1, %xmm2, %xmm2     # acc += ...
    vmulsd  %xmm3, %xmm0, %xmm1     # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1   # x2[j] + A*y_2[i]
    vmovsd  %xmm1, (%rdx,%r11,8)    # store back to x2

    incq    %r11
    jmp     .Lsc

.LstoreX1:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm0   # x1[i] + acc
    vmovsd  %xmm0, (%rsi,%r10,8)    # x1[i] = result

    leaq    (%r9,%rdi,8), %r9       # A row pointer += 8*n (next row)
    incq    %r10
    cmpq    %rdi, %r10              # i < n ?
    jb      .Louter

    vzeroupper
    ret
    .size   mvt, .-mvt
