# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   for i: for j: x1[i] += A[i*n + j] * y_1[j];
#   for i: for j: x2[i] += A[j*n + i] * y_2[j];
#
# Loop 1 is a vectorized (4-wide) dot product per row of A; the 4 partial sums
# are reduced to one scalar before the (up to 3 element) scalar tail is added,
# so the summation is reassociated (accepted per plan).
#
# Loop 2 is restructured by exchanging the loop nests:
#   for j: for i: x2[i] += A[j*n + i] * y_2[j];
# per element x2[i] the terms are still added in j = 0..n-1 order, so the
# rounding sequence is unchanged, while both A (row j) and x2 become
# consecutive streams (32 bytes per vector step, 4 doubles).
#
# GNU assembler, AT&T syntax, System V AMD64, Linux.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r15, rdi            # r15 = n
    mov     rbp, rsi            # rbp = x1
    mov     rbx, rdx            # rbx = x2
    mov     r12, rcx            # r12 = y_1
    mov     r13, r8             # r13 = y_2
    mov     r14, r9             # r14 = A

    # ------------------------------------------------------------------
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]   (vectorized dot product)
    # ------------------------------------------------------------------
    xor     rdi, rdi            # rdi = i
    xor     rsi, rsi            # rsi = byte offset of x1[i] (i*8)
.Lrow:
    # rax = i * n * 8 (byte offset of row i of A)
    mov     rax, rdi
    imul    rax, r15
    shl     rax, 3
    lea     r11, [r14 + rax]    # r11 = A + i*n (row pointer)
    mov     r8, r12             # r8 = y_1 pointer (reset each row)

    vxorpd  ymm0, ymm0, ymm0    # acc = 0 (4 double partial sums)

    mov     rcx, r15
    shr     rcx, 2              # number of 4-element groups
.L1vec:
    vmovupd ymm1, [r11]         # A[i*n + 4k .. 4k+3]
    vmovupd ymm2, [r8]          # y_1[4k .. 4k+3]
    vmulpd  ymm3, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm3
    add     r11, 32
    add     r8, 32
    dec     rcx
    jnz     .L1vec

    # reduce ymm0 (4 doubles) to a scalar partial sum in xmm1
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm1, xmm1, xmm0        # [s0+s2, s1+s3]
    vpermilpd xmm2, xmm1, 1         # [s1+s3, ...]
    vaddsd  xmm1, xmm1, xmm2        # s = s0+s1+s2+s3

    # scalar tail: last (n mod 4) elements of the row
    mov     rcx, r15
    and     rcx, 3
    jz      .L1notail
.L1tail:
    vmovsd  xmm2, [r11]         # A[i*n + k]
    vmovsd  xmm3, [r8]          # y_1[k]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  xmm1, xmm1, xmm2
    add     r11, 8
    add     r8, 8
    dec     rcx
    jnz     .L1tail
.L1notail:
    # x1[i] += s
    vaddsd  xmm1, xmm1, [rsi]
    vmovsd  [rsi], xmm1
    add     rsi, 8
    inc     rdi
    cmp     rdi, r15
    jb      .Lrow

    # ------------------------------------------------------------------
    # Loop 2, restructured: for j: for i: x2[i] += A[j*n+i] * y_2[j]
    # ------------------------------------------------------------------
    xor     rdi, rdi            # rdi = j
.Lcol:
    # b = y_2[j], broadcast to all lanes
    mov     rax, rdi
    shl     rax, 3              # byte offset j*8
    vmovsd  xmm0, [r13 + rax]   # scalar load (alignment not guaranteed)
    vbroadcastsd ymm0, xmm0      # ymm0 = xmm0 = [b, b, b, b]

    # rax = j * n * 8 (byte offset of row j of A)
    mov     rax, rdi
    imul    rax, r15
    shl     rax, 3
    lea     r11, [r14 + rax]    # r11 = A + j*n (row j pointer)
    mov     rsi, rbx            # rsi = x2 pointer (reset each j)

    mov     rcx, r15
    shr     rcx, 2              # number of 4-element groups
    jz      .L2tail
.L2vec:
    vmovupd ymm1, [r11]         # A[j*n + 4k .. 4k+3]
    vmovupd ymm2, [rsi]         # x2[4k .. 4k+3]
    vmulpd  ymm1, ymm1, ymm0
    vaddpd  ymm2, ymm2, ymm1
    vmovupd [rsi], ymm2
    add     r11, 32
    add     rsi, 32
    dec     rcx
    jnz     .L2vec

.L2tail:
    # 2-element tail chunk when (n mod 4) >= 2
    mov     rcx, r15
    and     rcx, 2
    jz      .L2skip2
    vmovupd xmm1, [r11]
    vmovupd xmm2, [rsi]
    vmulpd  xmm1, xmm1, xmm0    # xmm0 low 128 = [b, b]
    vaddpd  xmm2, xmm2, xmm1
    vmovupd [rsi], xmm2
    add     r11, 16
    add     rsi, 16
.L2skip2:
    # 1 scalar element when n is odd
    mov     rcx, r15
    and     rcx, 1
    jz      .L2skip1
    vmovsd  xmm1, [r11]         # A[j*n + i_last]
    vmulsd  xmm1, xmm1, xmm0    # * b (low lane of xmm0)
    vaddsd  xmm1, xmm1, [rsi]   # + x2[i_last]
    vmovsd  [rsi], xmm1
.L2skip1:
    inc     rdi
    cmp     rdi, r15
    jb      .Lcol

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
    .size   mvt, . - mvt
