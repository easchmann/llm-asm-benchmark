# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# System V AMD64: n -> rdi, alpha -> xmm0, beta -> xmm1, A -> rsi, B -> rdx,
#                 tmp -> rcx, x -> r8, y -> r9
#
# Computation: y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
#              tmp[i] = sum_j A[i][j]*x[j]   (scratch, contents unchecked)
#
# Only caller-saved registers are used; nothing needs saving across the call.

        .text
        .globl  gesummv
        .type   gesummv,@function
gesummv:
        # rdi = n (kept), rsi = current row of A, rdx = current row of B,
        # rsi/rdx are advanced by 8*n bytes per outer iteration.
        movq    %rdi, %rax
        andq    $-4, %rax              # rax = n & -4 : number of columns
                                       # handled by the vector loop
        xorl    %r10d, %r10d           # r10 = i = 0
.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2    # accumulator for A-row * x
        vxorpd  %ymm3, %ymm3, %ymm3    # accumulator for B-row * x
        xorl    %r11d, %r11d           # r11 = j = 0

        # ---- vectorized part: j from 0 to rax step 4 ----
.Lvec_loop:
        cmpq    %rax, %r11
        jae     .Lvec_done             # j >= n&-4 -> done with vector part
        vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5   # A[i][j..j+3] * x[j..j+3]
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm5   # B[i][j..j+3] * x[j..j+3]
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        jmp     .Lvec_loop
.Lvec_done:
        # reduce the 4 accumulator lanes down to lane 0
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2     # lane0 = s0+s1, lane1 = s2+s3
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3

        # ---- scalar tail: j from rax to n-1 ----
.Ltail_loop:
        cmpq    %rdi, %r11
        jae     .Ltail_done             # j >= n -> done
        vmovsd  (%r8,%r11,8), %xmm4     # x[j]
        vmulsd  (%rdx,%r11,8), %xmm4, %xmm5   # B[i][j] * x[j]
        vaddsd  %xmm5, %xmm3, %xmm3
        vmulsd  (%rsi,%r11,8), %xmm4, %xmm4   # A[i][j] * x[j]
        vaddsd  %xmm4, %xmm2, %xmm2
        incq    %r11
        jmp     .Ltail_loop
.Ltail_done:
        vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = full A-row partial dot product
        vhaddpd %xmm3, %xmm3, %xmm3     # lane0 = full B-row partial dot product

        # tmp[i] = A-sum
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rcx

        # y[i] = alpha * A-sum + beta * B-sum
        vmulsd  %xmm0, %xmm2, %xmm4
        vmulsd  %xmm1, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)
        addq    $8, %r9

        # advance to the next rows of A and B (8*n bytes = n doubles)
        lea     (%rsi,%rdi,8), %rsi
        lea     (%rdx,%rdi,8), %rdx
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow_loop              # while i < n

        vzeroupper
        ret
.Lend_gesummv:
        .size   gesummv, .Lend_gesummv - gesummv
