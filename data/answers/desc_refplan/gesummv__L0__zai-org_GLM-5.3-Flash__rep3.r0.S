# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx,
#                 x=r8, y=r9
#
# For each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]          (vector part + scalar remainder)
#   y[i]   = sum_j B[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*y[i]

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %rbx
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n & ~3  (vector column bound)
    movq    %rdi, %rbx
    shlq    $3, %rbx           # rbx = 8*n     (row stride in bytes)
    xorl    %r10d, %r10d       # r10 = i = 0

.Lrow_loop:                    # per row i
    vxorpd   %ymm2, %ymm2, %ymm2   # A partial sum accumulator
    vxorpd   %ymm3, %ymm3, %ymm3   # B partial sum accumulator
    xorl     %r11d, %r11d          # r11 = j = 0

.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4        # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2        # accA += Arow * x
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3        # accB += Brow * x
    addq    $4, %r11
   jmp     .Lvec_loop

.Lvec_done:
    # reduce 4-lane sums to a single scalar (order of additions differs,
    # results agree up to rounding)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd   %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd   %xmm4, %xmm3, %xmm3
    vhaddpd  %xmm2, %xmm2, %xmm2       # xmm2 = A-row sum
    vhaddpd  %xmm3, %xmm3, %xmm3       # xmm3 = B-row sum

    # scalar remainder: j = rax .. n-1
    movq    %rax, %r11
.Lscalar_loop:
    cmpq    %rdi, %r11
    jae     .Lscalar_done
    vmovsd  (%rsi,%r11,8), %xmm4       # A[i][j]
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4 # * x[j]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5       # B[i][j]
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5 # * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    vmulsd  %xmm2, %xmm0, %xmm4        # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5        # beta  * y[i]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm2, (%rcx)              # tmp[i] = A-row sum
    vmovsd  %xmm4, (%r9)               # y[i]   = alpha*tmp[i] + beta*y[i]
    addq    $8, %rcx
    addq    $8, %r9
    addq    %rbx, %rsi                 # advance A row pointer by 8*n
    addq    %rbx, %rdx                 # advance B row pointer by 8*n
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

    .size gesummv, .-gesummv
