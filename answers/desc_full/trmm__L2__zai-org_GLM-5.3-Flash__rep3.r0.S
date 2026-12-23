# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B in place, where A is m x m unit lower
# triangular (diagonal treated as 1, only strictly-lower entries used)
# and B is m x n.  All matrices row-major.
#
# Math:
#   (A^T B)[i][j] = sum_k A[k][i] * B[k][j]
# Since A is unit lower triangular, A[k][i] is relevant only for k >= i,
# with A[i][i] = 1, so:
#   B_new[i][j] = alpha * ( B_orig[i][j] + sum_{k>i} A[k][i] * B_orig[k][j] )
#
# Algorithm (in place, i ascending):
#   for i = 0 .. m-1:
#       B[i][*] *= alpha
#       for k = i+1 .. m-1:
#           B[i][*] += (alpha * A[k][i]) * B[k][*]
# Rows k > i are still original values when row i is processed, so the
# in-place update is correct.
#
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX/AVX2 only (no
# AVX-512, no FMA).

    .text
    .globl trmm
trmm:
    push   rbx
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 32

    # Save alpha on the stack and broadcast it to all lanes of ymm15.
    vmovsd QWORD PTR [rsp+8], xmm0
    vbroadcastsd ymm15, QWORD PTR [rsp+8]

    mov    r8, rdi                 # r8  = m
    mov    r9, rsi                 # r9  = n
    lea    r14, [r9*8]             # r14 = n*8   (B row stride in bytes)
    lea    r15, [r8*8]             # r15 = m*8   (A row stride in bytes)
    mov    r12, rcx                # r12 = current row i of B
    xor    r10d, r10d              # r10 = i, current row index

.Li_loop:
    cmp    r10, r8
    jae    .Ldone

    # ---- Step 1: B[i][*] *= alpha ------------------------------------
    mov    rax, r9
    and    rax, -4                 # rax = n & ~3 (number of columns in 4-wide blocks)
    xor    r11d, r11d              # r11 = j (column index)
    cmp    r11, rax
    jae    .Lstail
.Lsblk:
    vmulpd ymm0, ymm15, [r12 + r11*8]
    vmovupd [r12 + r11*8], ymm0
    add    r11, 4
    cmp    r11, rax
    jb     .Lsblk
.Lstail:
    cmp    r11, r9                 # scalar remainder of the row
    jae    .Lscaled
    vmulsd xmm0, xmm15, [r12 + r11*8]
    vmovsd QWORD PTR [r12 + r11*8], xmm0
    inc    r11
    jmp    .Lstail
.Lscaled:

    # ---- Step 2: add contributions from rows k = i+1 .. m-1 ----------
    mov    r13, r8
    sub    r13, r10
    dec    r13                     # r13 = m - i - 1 (iterations to do)
    jz     .Lnext_i

    mov    rax, r10
    shl    rax, 3
    lea    rbx, [rdx + rax]        # rbx = &A[0][i]
    mov    rax, r10
    imul   rax, r15                # i * m * 8 bytes
    add    rbx, rax
    add    rbx, r15                # rbx = &A[i+1][i]  (element A[k][i], k = i+1)
    lea    rbp, [r12 + r14]        # rbp = &B[i+1][0]

.Lk_loop:
    vbroadcastsd ymm2, QWORD PTR [rbx]   # ymm2 = A[k][i] in all lanes
    vmulpd ymm2, ymm2, ymm15             # ymm2 = alpha * A[k][i]

    mov    rax, r9
    and    rax, -4                # 4-wide block count
    xor    r11d, r11d
    cmp    r11, rax
    jae    .Ljtail
.Ljblk:
    vmulpd ymm1, ymm2, [rbp + r11*8]     # alpha*A[k][i] * B[k][j..j+3]
    vaddpd ymm0, ymm1, [r12 + r11*8]     # += B[i][j..j+3]
    vmovupd [r12 + r11*8], ymm0
    add    r11, 4
    cmp    r11, rax
    jb     .Ljblk
.Ljtail:
    cmp    r11, r9                 # scalar remainder columns
    jae    .Lknext
    vmulsd xmm1, xmm2, [rbp + r11*8]     # xmm2 low lane == alpha*A[k][i]
    vaddsd xmm1, xmm1, QWORD PTR [r12 + r11*8]
    vmovsd QWORD PTR [r12 + r11*8], xmm1
    inc    r11
    jmp    .Ljtail
.Lknext:
    add    rbx, r15                # advance A column pointer to next k
    add    rbp, r14                # advance B row pointer to next k
    dec    r13
    jnz    .Lk_loop

.Lnext_i:
    add    r12, r14                # move to next row of B
    inc    r10
    jmp    .Li_loop

.Ldone:
    vzeroupper
    add    rsp, 32
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    pop    rbx
    ret
