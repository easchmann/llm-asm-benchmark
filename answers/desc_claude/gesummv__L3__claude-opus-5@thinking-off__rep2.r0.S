    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
#   for i in 0..n-1:
#       sa = sum_j A[i*n+j]*x[j]
#       sb = sum_j B[i*n+j]*x[j]
#       y[i] = alpha*sa + beta*sb
#
# Both dot products are computed in a single pass over x so that each
# x element is loaded only once per row.  Row-major access of A and B
# is fully sequential.  tmp is not needed.

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm14           # alpha
    vmovapd %xmm1, %xmm15           # beta

    movq    %rsi, %r10              # A row pointer
    movq    %rdx, %r11              # B row pointer
    xorq    %rax, %rax              # i = 0

    movq    %rdi, %rdx
    andq    $-8, %rdx               # n8 = n & ~7 : vector loop bound

.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2     # accA0
    vxorpd  %xmm3, %xmm3, %xmm3     # accA1
    vxorpd  %xmm4, %xmm4, %xmm4     # accB0
    vxorpd  %xmm5, %xmm5, %xmm5     # accB1

    xorq    %rsi, %rsi              # j = 0
    testq   %rdx, %rdx
    jz      .Lreduce

.Lloop8:
    vmovupd (%r8,%rsi,8), %ymm6     # x[j   .. j+3]
    vmovupd 32(%r8,%rsi,8), %ymm7   # x[j+4 .. j+7]

    vmovupd (%r10,%rsi,8), %ymm8    # A row
    vmovupd 32(%r10,%rsi,8), %ymm9
    vmovupd (%r11,%rsi,8), %ymm10   # B row
    vmovupd 32(%r11,%rsi,8), %ymm11

    vmulpd  %ymm6, %ymm8, %ymm8
    vmulpd  %ymm7, %ymm9, %ymm9
    vmulpd  %ymm6, %ymm10, %ymm10
    vmulpd  %ymm7, %ymm11, %ymm11

    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm5, %ymm5

    addq    $8, %rsi
    cmpq    %rdx, %rsi
    jb      .Lloop8

.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm2, %xmm3
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm2, %xmm2, %xmm3
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm3, %xmm2, %xmm2     # sa
    vaddsd  %xmm5, %xmm4, %xmm4     # sb

    cmpq    %rdi, %rsi
    jae     .Lstore

.Ltail:
    vmovsd  (%r8,%rsi,8), %xmm6
    vmovsd  (%r10,%rsi,8), %xmm8
    vmovsd  (%r11,%rsi,8), %xmm10
    vmulsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm10, %xmm4, %xmm4
    incq    %rsi
    cmpq    %rdi, %rsi
    jb      .Ltail

.Lstore:
    vmulsd  %xmm14, %xmm2, %xmm2    # alpha * sa
    vmulsd  %xmm15, %xmm4, %xmm4    # beta  * sb
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)

    leaq    (%r10,%rdi,8), %r10     # next A row
    leaq    (%r11,%rdi,8), %r11     # next B row
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lrow

    vzeroupper
.Ldone:
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
