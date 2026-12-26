# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:  rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y,
#                  xmm0=alpha, xmm1=beta
#
# For each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
#
# Inner loop vectorized 4 doubles per iteration (pure AVX, no FMA),
# with a scalar (SSE2) tail for the remaining 1-3 elements.
# The horizontal reduction is done with vextractf128/vunpckhpd,
# and the scalar tail partial sums are folded in afterwards.
#
# Note: alpha is kept in xmm8 and beta in xmm9 for the whole function,
# since xmm0/xmm1 are overwritten by the accumulators/reductions.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    push   %rbx
    push   %rbp
    push   %r14

    movq    %rdi, %rbx              # rbx = n
    vmovapd %xmm0, %xmm8            # xmm8 = alpha
    vmovapd %xmm1, %xmm9            # xmm9 = beta
    movq    %r8,  %r14              # r14 = base x pointer (reset every row)
    leaq    (%r9,%rbx,8), %rbp      # rbp = y + n*8  (outer row-loop end)

    # limitBytes = (n & ~3) * 8 : byte length of the 4-wide prefix of a row
    movq    %rbx, %r11
    andq    $-4, %r11
    shlq    $3, %r11

.Lrow_loop:
    movq    %r14, %r8               # r8 = x, restart at element 0 for this row
    leaq    (%rsi,%r11), %r10       # r10 = vector-loop end for this row
    leaq    (%rsi,%rbx,8), %rax     # rax = full-row end (rsi + n*8)

    vxorpd  %ymm0, %ymm0, %ymm0     # vector A-row sum
    vxorpd  %ymm1, %ymm1, %ymm1     # vector B-row sum
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar A-row tail sum
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar B-row tail sum

    # ---- vector loop: 4 doubles per iteration (AVX, no FMA) ----
.Lvec_loop:
    cmpq    %r10, %rsi
    jae     .Lvec_tail
    vmovupd (%rsi), %ymm2           # A[row][j .. j+3]
    vmovupd (%r8),  %ymm3           # x[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # sumA += A*x
    vmovupd (%rdx), %ymm2           # B[row][j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     # sumB += B*x
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r8
    jmp     .Lvec_loop

    # ---- scalar tail: remaining 1-3 elements (0 iterations if n%4==0) ----
.Lvec_tail:
    cmpq    %rax, %rsi
    jae     .Lrow_finish
    vmovsd  (%rsi), %xmm4
    vmulsd  (%r8),  %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # sumA_tail += A*x
    vmovsd  (%rdx), %xmm4
    vmulsd  (%r8),  %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3     # sumB_tail += B*x
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    jmp     .Lvec_tail

    # ---- finish the row: horizontal reductions + final combine ----
.Lrow_finish:
    # sumA = horizontal sum of ymm0 (result in xmm0)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    # sumB = horizontal sum of ymm1 (result in xmm1)
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    # fold in the scalar tail partial sums (zero when the tail was empty)
    vaddsd  %xmm2, %xmm0, %xmm0     # sumA = vector part + tail part
    vaddsd  %xmm3, %xmm1, %xmm1     # sumB = vector part + tail part

    # tmp[i] = sumA
    vmovsd  %xmm0, (%rcx)
    # y[i] = alpha*sumA + beta*sumB
    vmovapd %xmm8, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4     # alpha * sumA
    vmovapd %xmm9, %xmm5
    vmulsd  %xmm9, %xmm5, %xmm5     # beta * sumB   (was wrongly xmm1, which
                                    #  had been clobbered by the reduction)
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    addq    $8, %rcx                # advance tmp
    addq    $8, %r9                 # advance y
    cmpq    %rbp, %r9
    jne     .Lrow_loop

    vzeroupper
    pop     %r14
    pop     %rbp
    pop     %rbx
    ret
    .size   gesummv, .-gesummv
