# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx, x=r8, y=r9
#
# For each row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        # r10 = row index i, r11 = column index j, rax = n & -4
        xorl    %r10d, %r10d
        movq    %rdi, %rax
        andq    $-4, %rax
.Louter:
        vpxor   %ymm2, %ymm2, %ymm2     # A-row accumulator
        vpxor   %ymm3, %ymm3, %ymm3     # B-row accumulator
        xorl    %r11d, %r11d

.Lvec:
        cmpq    %rax, %r11
        jae     .Lreduce
        vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        jmp     .Lvec

.Lreduce:
        # horizontal sum of ymm2 -> xmm2
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vmovhlps %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        # horizontal sum of ymm3 -> xmm3
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vmovhlps %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        # scalar tail: j from rax while j < n
.Ltail:
        cmpq    %rdi, %r11
        jae     .Lstore
        vmovsd  (%rsi,%r11,8), %xmm4
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  (%rdx,%r11,8), %xmm4
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        incq    %r11
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = A-sum
        vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
        vmulsd  %xmm3, %xmm1, %xmm5     # beta  * B-sum
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)     # y[i]

        leaq    (%rsi,%rdi,8), %rsi     # advance A row pointer
        leaq    (%rdx,%rdi,8), %rdx     # advance B row pointer
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Louter

        vzeroupper
        ret
        .size   gesummv, .-gesummv
