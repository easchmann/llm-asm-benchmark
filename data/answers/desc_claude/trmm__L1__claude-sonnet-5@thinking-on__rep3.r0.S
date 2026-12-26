# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B
#
# A is unit lower triangular (m x m, row-major): only A[k*m+i] for k>i used.
# B is m x n, row-major, read and overwritten.
#
# for i in 0..m-1:
#     for k in i+1..m-1:
#         for j in 0..n-1:
#             B[i][j] += A[k][i] * B[k][j]
#     for j in 0..n-1:
#         B[i][j] *= alpha
#
# Rows are processed in increasing order of i, and each row i only reads
# rows k > i (which are still unmodified originals at that point), so the
# accumulation can be done directly in-place into B[i][*].

    .globl trmm
    .text
trmm:
    push %r12
    push %r13
    push %r14
    push %r15

    vbroadcastsd %xmm0, %ymm9      # ymm9 = alpha in all 4 lanes

    movq %rsi, %r15
    andq $-4, %r15                 # r15 = n4 = n rounded down to multiple of 4

    movq %rdi, %r13
    shlq $3, %r13                  # r13 = m*8  (row stride of A, bytes)
    movq %rsi, %r14
    shlq $3, %r14                  # r14 = n*8  (row stride of B, bytes)

    movq %rcx, %r11                # r11 = rowB_i, starts at B (row 0)
    xorq %r8, %r8                  # i = 0

.Louter_i:
    cmpq %rdi, %r8
    jge .Ldone

    leaq 1(%r8), %r9               # k = i+1
    movq %r11, %r12
    addq %r14, %r12                # rowB_k = rowB_i + n*8  (row i+1)

.Linner_k:
    cmpq %rdi, %r9
    jge .Lscale_row

    movq %r9, %rax
    imulq %r13, %rax               # rax = k*m*8
    addq %rdx, %rax                # rax = A + k*m*8
    leaq (%rax,%r8,8), %rax        # rax = &A[k][i]
    vbroadcastsd (%rax), %ymm1     # ymm1 = A[k][i] broadcast to all lanes

    xorq %r10, %r10                # j = 0
.Lcol_vec:
    cmpq %r15, %r10
    jge .Lcol_rem
    vmovupd (%r11,%r10,8), %ymm3   # B[i][j..j+3]
    vmovupd (%r12,%r10,8), %ymm4   # B[k][j..j+3]
    vmulpd %ymm1, %ymm4, %ymm4     # ymm4 = A[k][i] * B[k][j..]
    vaddpd %ymm4, %ymm3, %ymm3     # ymm3 += ymm4
    vmovupd %ymm3, (%r11,%r10,8)
    addq $4, %r10
    jmp .Lcol_vec

.Lcol_rem:
    cmpq %rsi, %r10
    jge .Lcol_done
    vmovsd (%r11,%r10,8), %xmm3
    vmovsd (%r12,%r10,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%r10,8)
    incq %r10
    jmp .Lcol_rem

.Lcol_done:
    addq %r14, %r12                # advance to next k row
    incq %r9
    jmp .Linner_k

.Lscale_row:
    xorq %r10, %r10                # j = 0
.Lscale_vec:
    cmpq %r15, %r10
    jge .Lscale_rem
    vmovupd (%r11,%r10,8), %ymm3
    vmulpd %ymm9, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%r10,8)
    addq $4, %r10
    jmp .Lscale_vec

.Lscale_rem:
    cmpq %rsi, %r10
    jge .Lscale_done
    vmovsd (%r11,%r10,8), %xmm3
    vmulsd %xmm9, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%r10,8)
    incq %r10
    jmp .Lscale_rem

.Lscale_done:
    addq %r14, %r11                # advance rowB_i to next row
    incq %r8
    jmp .Louter_i

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
