# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n(rdi)  alpha(xmm0)  beta(xmm1)  A(rsi)  B(rdx)  tmp(rcx)  x(r8)  y(r9)
#
# Uses only AVX (256-bit), separate multiply and add, AT&T syntax.

    .text
    .p2align 4
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rax = n & -4 (columns handled by the vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %r10d, %r10d            # row index i = 0

.Lrow_loop:
    vpxor   %ymm2, %ymm2, %ymm2     # accumulator for A row * x
    vpxor   %ymm3, %ymm3, %ymm3     # accumulator for B row * x
    xorl    %r11d, %r11d            # column index j = 0

.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal reduction of ymm2 (A sum)
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # lanes 0,1 hold l0+l2, l1+l3
    vhaddpd %ymm2, %ymm2, %ymm2     # low 64 bits = full sum
    # horizontal reduction of ymm3 (B sum)
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3

    # scalar tail for columns j = (n & -4) .. n-1
    movq    %rax, %r11
.Lscal_loop:
    cmpq    %rdi, %r11
    jae     .Lscal_done
    vmovsd  (%rsi,%r11,8), %xmm4    # A[i][j]
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscal_loop

.Lscal_done:
    # tmp[i] = A-sum
    vmovsd  %xmm2, (%rcx)
    # y[i] = alpha * A-sum + beta * B-sum
    vmulsd  %xmm2, %xmm0, %xmm4
    vmulsd  %xmm3, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    # advance row pointers and output pointers
    addq    $8, %rcx
    addq    $8, %r9
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx
    addq    $1, %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv
