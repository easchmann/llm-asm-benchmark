# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n    -> rdi      alpha -> xmm0     beta  -> xmm1
#   A    -> rsi      B     -> rdx      tmp   -> rcx
#   x    -> r8       y     -> r9
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i*n+j]*x[j]
#
# Uses AVX (256-bit) for the inner product, scalar tail for j not a
# multiple of 4. Computes 8*n row stride once per row; keeps n in rdi,
# loop counter in r10, column index j in r11, vector limit in rax.

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %r10              # r10 = outer counter (n rows)

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for A row
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator for B row
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & ~3  (vector part limit)
    xorl    %r11d, %r11d            # j = 0
    cmpq    %rax, %r11
    jae     .Lscalar_loop

.Lvec_loop:
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3] (unaligned load)
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5   # A row * x
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5   # B row * x
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %r11              # j < n ?
    jae     .Lstore
    movsd   (%rsi,%r11,8), %xmm4    # A[i][j]
    mulsd   (%r8,%r11,8), %xmm4     # * x[j]
    addsd   %xmm4, %xmm2
    movsd   (%rdx,%r11,8), %xmm4    # B[i][j]
    mulsd   (%r8,%r11,8), %xmm4     # * x[j]
    addsd   %xmm4, %xmm3
    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    # reduce ymm2 (A sum) and ymm3 (B sum) to scalars in xmm2 / xmm3
    vextractf128 $1, %ymm2, %xmm4
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm4, %xmm2, %xmm2     # add high lane pair
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm2, %xmm4
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm4, %xmm2, %xmm2     # add remaining lanes
    vaddsd  %xmm5, %xmm3, %xmm3

    vmovsd  %xmm2, (%rcx)           # tmp[i] = A sum
    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5     # beta  * B sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)            # y[i]

    addq    $8, %rcx                # next tmp element
    addq    $8, %r9                 # next y element
    leaq    (,%rdi,8), %r11         # 8*n bytes per matrix row
    addq    %r11, %rsi              # advance A row pointer
    addq    %r11, %rdx              # advance B row pointer
    decq    %r10
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
