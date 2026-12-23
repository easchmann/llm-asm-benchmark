    .text
    .globl  mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# n = rdi, x1 = rsi, x2 = rdx, y_1 = rcx, y_2 = r8, A = r9
# r9  : pointer to current row of A (advances by 8*n per row)
# r10 : row index i
# r11 : column index j
# rax : n & -4  (vector-loop bound)
# ymm2: 4-lane accumulator for the row dot product (x1 contribution)
# ymm3: y_2[i] broadcast to all lanes (low lane reused in scalar part)
# ymm4, ymm5: temporaries

mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # sum = 0
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] in all lanes

    xorl    %r11d, %r11d            # j = 0

# ---- vector part: 4 columns per iteration ----
.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done

    vmovupd (%r9,%r11,8), %ymm4     # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # sum += A[i][j..j+3] * y_1[j..j+3]

    vmulpd  %ymm3, %ymm4, %ymm5     # A[i][j..j+3] * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)    # x2[j..j+3] += A[i][j..j+3] * y_2[i]

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # reduce ymm2 to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # lane0 = full sum

# ---- scalar part: remaining columns (n & 3) or all if n < 4 ----
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    vmovsd  (%r9,%r11,8), %xmm4     # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # sum += A[i][j] * y_1[j]

    vmulsd  %xmm3, %xmm4, %xmm5     # A[i][j] * y_2[i]  (xmm3 low = y_2[i])
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)    # x2[j] += A[i][j] * y_2[i]

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)    # x1[i] += sum

    leaq    (%r9,%rdi,8), %r9       # advance A row pointer by 8*n
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
