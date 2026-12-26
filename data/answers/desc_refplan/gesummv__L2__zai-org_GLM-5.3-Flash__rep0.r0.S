# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# computes y = alpha * A x + beta * B x ; tmp[i] holds the intermediate A x.
#
# System V register map on entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# Internal registers:
#   rax = n & -4            (number of elements handled vectorized per row)
#   r10 = row index i
#   r11 = column index j
#   ymm2 = partial sum of A row * x
#   ymm3 = partial sum of B row * x
#   ymm4, ymm5 = temporaries
#   rsi, rdx advance by 8*n bytes per row (current row of A / B)
#
# Only caller-saved registers are used; no function calls.

    .text
    .globl gesummv
gesummv:
    # rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %r10d, %r10d            # i = 0
    jmp     .Louter_check

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # accB = 0
    xorl    %r11d, %r11d            # j = 0
    jmp     .Lvec_check

    # ---- vectorized part: j = 0 .. (n & -4) step 4 ----
.Lvec:
    vmovupd (%r8,%r11,8), %ymm4     # xv   = x[j .. j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # av   = A[i][j .. j+3]
    vmulpd  %ymm5, %ymm4, %ymm4     # av*xv
    vaddpd  %ymm4, %ymm2, %ymm2     # accA += av*xv
    vmovupd (%rdx,%r11,8), %ymm5    # bv   = B[i][j .. j+3]
    vmulpd  %ymm5, %ymm4, %ymm5     # bv*xv   (ymm4 still holds xv)
    vaddpd  %ymm5, %ymm3, %ymm3     # accB += bv*xv
    addq    $4, %r11
.Lvec_check:
    cmpq    %rax, %r11
    jb      .Lvec                   # while j < n & -4

    # ---- reduce 4-lane accumulators to scalars ----
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # lane0 += lane2, lane1 += lane3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = full sum of A row
    vhaddpd %xmm3, %xmm3, %xmm3     # low lane = full sum of B row

    # ---- scalar tail: j = r11 .. n-1 ----
    jmp     .Ltail_check
.Ltail:
    vmovsd  (%r8,%r11,8), %xmm4     # xj = x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm4   # xj * A[i][j]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4   # xj * B[i][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %r11
.Ltail_check:
    cmpq    %r11, %rdi
    jbe     .Ltail_done             # exit when j >= n
    jmp     .Ltail
.Ltail_done:
    # tmp[i] = sum(A row * x)
    vmovsd  %xmm2, (%rcx,%r10,8)
    # y[i] = alpha * sumA + beta * sumB   (xmm0 / xmm1 kept intact)
    vmulsd  %xmm2, %xmm0, %xmm4
    vmulsd  %xmm3, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)

    # advance row pointers by one row (n doubles)
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r10
.Louter_check:
    cmpq    %r10, %rdi
    ja      .Louter                 # while i < n

    vzeroupper
    ret
    .type   gesummv, @function
    .size   gesummv, .-gesummv
