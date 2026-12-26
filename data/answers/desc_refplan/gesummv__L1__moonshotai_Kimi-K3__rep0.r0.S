    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V: n = rdi, A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
#           alpha = xmm0, beta = xmm1
#
# rsi and rdx walk the current rows of A and B (advance 8*n per row).
# r10 = row index i, r11 = column index j, rax = n & -4.
# ymm2 = A-row partial sums, ymm3 = B-row partial sums.
# Only caller-saved registers are used.

gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = columns handled by the vector loop
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %r10, %rdi
    jle     .Ldone                  # while (i < n)

    vxorpd  %ymm2, %ymm2, %ymm2     # sum for A row
    vxorpd  %ymm3, %ymm3, %ymm3     # sum for B row
    xorl    %r11d, %r11d            # j = 0

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done              # while (j < n & -4)
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # reduce ymm2 to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # [low+high lanes]
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # full sum in low double
    # reduce ymm3 to a scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done           # while (j < n)
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # += A[i][j] * x[j]
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # += B[i][j] * x[j]
    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = sum A[i][*] * x[*]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * sum B[i][*] * x[*]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i] = alpha*tmp[i] + beta*(B*x)[i]

    leaq    (%rsi,%rdi,8), %rsi     # advance A row pointer by 8*n
    leaq    (%rdx,%rdi,8), %rdx     # advance B row pointer by 8*n
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
