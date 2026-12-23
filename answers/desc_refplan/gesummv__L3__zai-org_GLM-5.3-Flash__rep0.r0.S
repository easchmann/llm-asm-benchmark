# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
#
# System V: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx, x=r8, y=r9
#
# Per row: accumulate A-row*x and B-row*x in ymm2/ymm3 over the 4-wide
# vector part (j < (n & ~3)), reduce to scalars, finish the tail columns
# with scalar FMA, write y[i]. Row pointers advance by 8*n bytes per row.

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %rcx
        shlq    $3, %rcx                # rcx = 8*n, row-stride in bytes
        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n & ~3  (vector column bound)
        movq    %rdi, %r10              # r10 = row count

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     # A accumulator
        vxorpd  %ymm3, %ymm3, %ymm3     # B accumulator
        xorl    %r11d, %r11d            # j = 0

.Lvec:
        cmpq    %rax, %r11              # j >= (n & ~3) ?
        jae     .Lreduce
        vmovupd  (%r8,%r11,8), %ymm4    # x[j..j+3]
        vfmadd231pd (%rsi,%r11,8), %ymm4, %ymm2   # A_acc += A[i][j..j+3]*x
        vfmadd231pd (%rdx,%r11,8), %ymm4, %ymm3   # B_acc += B[i][j..j+3]*x
        addq    $4, %r11
        jmp     .Lvec

.Lreduce:
        vextractf128 $1, %ymm2, %xmm5   # xmm5 = [a2,a3]
        vextractf128 $1, %ymm3, %xmm6   # xmm6 = [b2,b3]
        vaddpd  %xmm2, %xmm5, %xmm5     # xmm5 = [a0+a2, a1+a3]
        vaddpd  %xmm3, %xmm6, %xmm6     # xmm6 = [b0+b2, b1+b3]
        vunpckhpd %xmm5, %xmm5, %xmm4   # xmm4 = (a1+a3) in both halves
        vunpckhpd %xmm6, %xmm6, %xmm7   # xmm7 = (b1+b3) in both halves
        vaddsd  %xmm4, %xmm5, %xmm5     # xmm5 = A-row partial sum
        vaddsd  %xmm7, %xmm6, %xmm6     # xmm6 = B-row partial sum

.Lscalar:
        cmpq    %rdi, %r11              # j >= n ?
        jae     .Lstore
        vmovsd   (%r8,%r11,8), %xmm4    # x[j]
        vfmadd231sd (%rsi,%r11,8), %xmm4, %xmm5   # asum += A[i][j]*x[j]
        vfmadd231sd (%rdx,%r11,8), %xmm4, %xmm6   # bsum += B[i][j]*x[j]
        incq    %r11
        jmp     .Lscalar

.Lstore:
        vmulsd   %xmm0, %xmm5, %xmm4    # xmm4 = alpha * asum
        vfmadd231sd %xmm6, %xmm1, %xmm4 # xmm4 += beta * bsum
        vmovsd   %xmm4, (%r9)           # y[i] = result
        addq    $8, %r9
        addq    %rcx, %rsi              # advance A row pointer
        addq    %rcx, %rdx              # advance B row pointer
        decq    %r10
        jne     .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv
