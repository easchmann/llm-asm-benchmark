# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi = n      xmm0 = alpha
#   rsi = A      xmm1 = beta
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# tmp[i] = sum_j A[i][j]*x[j]
# y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    mov     rax, rdi
    and     rax, -4             # rax = n & -4 (vector column limit)
    xor     r10d, r10d          # r10 = row index i

.Lrow_loop:
    vxorpd  ymm2, ymm2, ymm2    # A-row accumulator
    vxorpd  ymm3, ymm3, ymm3    # B-row accumulator
    xor     r11d, r11d          # r11 = column index j
    test    rax, rax
    jz      .Lreduce

.Lvec_loop:
    vmovupd ymm4, [r8 + r11*8]          # x[j..j+3]
    vmulpd  ymm5, ymm4, [rsi + r11*8]   # A[i][j..j+3] * x[j..j+3]
    vaddpd  ymm2, ymm2, ymm5
    vmulpd  ymm5, ymm4, [rdx + r11*8]   # B[i][j..j+3] * x[j..j+3]
    vaddpd  ymm3, ymm3, ymm5
    add     r11, 4
    cmp     r11, rax
    jb      .Lvec_loop

.Lreduce:
    # reduce ymm2 (A sum) to scalar in xmm2
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vunpckhpd xmm5, xmm2, xmm2
    vaddsd  xmm2, xmm2, xmm5
    # reduce ymm3 (B sum) to scalar in xmm3
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vunpckhpd xmm5, xmm3, xmm3
    vaddsd  xmm3, xmm3, xmm5

    mov     r11, rax
.Lscalar_loop:
    cmp     r11, rdi
    jae     .Lstore
    vmovsd  xmm4, [r8 + r11*8]           # x[j]
    vmulsd  xmm5, xmm4, [rsi + r11*8]    # A[i][j] * x[j]
    vaddsd  xmm2, xmm2, xmm5
    vmulsd  xmm5, xmm4, [rdx + r11*8]    # B[i][j] * x[j]
    vaddsd  xmm3, xmm3, xmm5
    inc     r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  [rcx + r10*8], xmm2          # tmp[i] = A sum
    vmulsd  xmm4, xmm0, xmm2             # alpha * tmp[i]
    vmulsd  xmm5, xmm1, xmm3             # beta * B sum
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9 + r10*8], xmm4           # y[i]

    lea     rsi, [rsi + rdi*8]           # advance A row pointer by 8*n
    lea     rdx, [rdx + rdi*8]           # advance B row pointer by 8*n
    inc     r10
    cmp     r10, rdi
    jb      .Lrow_loop

    vzeroupper
    ret
