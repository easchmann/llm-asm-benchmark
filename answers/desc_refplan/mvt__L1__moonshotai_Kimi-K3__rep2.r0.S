# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
#   A is n x n row-major.  One pass over A, row by row:
#     x1[i] += sum_j A[i][j]  * y_1[j]
#     x2[j] +=       A[i][j]  * y_2[i]        (accumulated over i)
#
#   r9  walks the rows of A (advances by 8*n per row)
#   r10 = i (row index)
#   r11 = j (column index)
#   rax = n & -4  (end of the 4-wide vector part)
#   ymm2 accumulates the row dot product for x1[i]
#   ymm3 = y_2[i] broadcast to all four lanes
#   Only caller-saved registers are used.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax              # rax = n & -4
    andq    $-4, %rax

    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Ldone                  # while (i < n)

    vxorpd  %ymm2, %ymm2, %ymm2     # dot product accumulator = 0
    vbroadcastsd (%r8,%r10,8), %ymm3  # ymm3 = {y_2[i],...x4}

    xorl    %r11d, %r11d            # j = 0

# ---- vector part: 4 columns at a time -------------------------------
.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done              # while (j < n & -4)

    vmovupd (%r9,%r11,8), %ymm4     # ymm4 = A[i][j..j+3]

    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5   # A * y_1[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2           # accumulate into dot product

    vmulpd  %ymm3, %ymm4, %ymm4           # A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4   # + x2[j..j+3]
    vmovupd %ymm4, (%rdx,%r11,8)          # store back

    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

# ---- reduce ymm2 (4 lanes) to one scalar in xmm2 --------------------
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2     # lane0 = a0+a2, lane1 = a1+a3
    vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = a0+a1+a2+a3

# ---- scalar tail: remaining columns (j < n) --------------------------
.Lscalar_loop:
    cmpq    %rdi, %r11
    jae     .Lrow_end               # while (j < n)

    vmovsd  (%r9,%r11,8), %xmm4     # xmm4 = A[i][j]

    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5   # A * y_1[j]
    vaddsd  %xmm5, %xmm2, %xmm2           # dot product

    vmulsd  %xmm3, %xmm4, %xmm4           # A * y_2[i]  (low lane of ymm3)
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4   # + x2[j]
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop
.Lrow_end:

# ---- x1[i] += dot product -------------------------------------------
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    leaq    (%r9,%rdi,8), %r9       # advance A to next row
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
