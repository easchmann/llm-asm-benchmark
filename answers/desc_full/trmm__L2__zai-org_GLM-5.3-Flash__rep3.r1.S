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
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    # Save alpha on the stack and broadcast it to all lanes of ymm15.
    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm15

    mov    %rdi, %r8                 # r8  = m
    mov    %rsi, %r9                 # r9  = n
    lea    0(,%r9,8), %r14           # r14 = n*8   (B row stride in bytes)
    lea    0(,%r8,8), %r15           # r15 = m*8   (A row stride in bytes)
    mov    %rcx, %r12                # r12 = current row i of B
    xor    %r10d, %r10d              # r10 = i, current row index

.Li_loop:
    cmp    %r8, %r10
    jae    .Ldone

    # ---- Step 1: B[i][*] *= alpha ------------------------------------
    mov    %r9, %rax
    and    $-4, %rax                 # rax = n & ~3 (4-wide blocks)
    xor    %r11d, %r11d              # r11 = j (column index)
    cmp    %rax, %r11
    jae    .Lstail
.Lsblk:
    vmulpd (%r12,%r11,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r12,%r11,8)
    add    $4, %r11
    cmp    %rax, %r11
    jb     .Lsblk
.Lstail:
    cmp    %r9, %r11                 # scalar remainder of the row
    jae    .Lscaled
    vmulsd (%r12,%r11,8), %xmm15, %xmm0
    vmovsd %xmm0, (%r12,%r11,8)
    inc    %r11
    jmp    .Lstail
.Lscaled:

    # ---- Step 2: add contributions from rows k = i+1 .. m-1 ----------
    mov    %r8, %r13
    sub    %r10, %r13
    dec    %r13                      # r13 = m - i - 1 (iterations to do)
    jz     .Lnext_i

    mov    %r10, %rax
    shl    $3, %rax
    lea    (%rdx,%rax), %rbx         # rbx = &A[0][i]
    mov    %r10, %rax
    imul   %r15, %rax                # i * m * 8 bytes
    add    %rax, %rbx
    add    %r15, %rbx                # rbx = &A[i+1][i]
    lea    (%r12,%r14), %rbp         # rbp = &B[i+1][0]

.Lk_loop:
    vbroadcastsd (%rbx), %ymm2       # ymm2 = A[k][i] in all lanes
    vmulpd %ymm15, %ymm2, %ymm2      # ymm2 = alpha * A[k][i]

    mov    %r9, %rax
    and    $-4, %rax
    xor    %r11d, %r11d
    cmp    %rax, %r11
    jae    .Ljtail
.Ljblk:
    vmulpd (%rbp,%r11,8), %ymm2, %ymm1
    vaddpd (%r12,%r11,8), %ymm1, %ymm0
    vmovupd %ymm0, (%r12,%r11,8)
    add    $4, %r11
    cmp    %rax, %r11
    jb     .Ljblk
.Ljtail:
    cmp    %r9, %r11                 # scalar remainder columns
    jae    .Lknext
    vmulsd (%rbp,%r11,8), %xmm2, %xmm1
    vaddsd (%r12,%r11,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%r11,8)
    inc    %r11
    jmp    .Ljtail
.Lknext:
    add    %r15, %rbx                # advance A column pointer to next k
    add    %r14, %rbp                # advance B row pointer to next k
    dec    %r13
    jnz    .Lk_loop

.Lnext_i:
    add    %r14, %r12                # move to next row of B
    inc    %r10
    jmp    .Li_loop

.Ldone:
    vzeroupper
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
