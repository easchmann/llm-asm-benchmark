# gesummv: y = alpha * (A*x) + beta * (B*x), where tmp[i] = sum_j A[i][j]*x[j]
#          and y[i] = alpha*tmp[i] + beta*sum_j B[i][j]*x[j].
# tmp is used only as scratch (final contents unobserved), so the per-row
# dot products are kept in registers and never written back.
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
#                 tmp=rcx, x=r8, y=r9

    .text
    .globl gesummv
    .p2align 4
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    subq    $16, %rsp

    movsd   %xmm0, (%rsp)           # save alpha
    movsd   %xmm1, 8(%rsp)          # save beta

    movq    %rdi, %r10              # r10 = n
    movq    %rsi, %r12              # r12 = A row pointer
    movq    %rdx, %r13              # r13 = B row pointer
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = n & ~3  (vector part limit)

    xorl    %ebx, %ebx              # i = 0

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # xmm0/ymm0 = accA (A row dot x)
    vxorpd  %ymm1, %ymm1, %ymm1     # xmm1/ymm1 = accB (B row dot x)
    xorl    %ecx, %ecx              # j = 0

.Lvec:
    vmovupd (%r8,%rcx,8), %ymm2     # x[j..j+3]
    vmovupd (%r12,%rcx,8), %ymm3    # A[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # A*x
    vaddpd  %ymm3, %ymm0, %ymm0     # accA += A*x
    vmovupd (%r13,%rcx,8), %ymm4    # B[i][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4     # B*x
    vaddpd  %ymm4, %ymm1, %ymm1     # accB += B*x
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .Lvec

.Ltail:                             # scalar cleanup for j = n&~3 .. n-1
    cmpq    %r10, %rcx
    jae     .Ltail_done
    vmovsd  (%r12,%rcx,8), %xmm2
    vmulsd  (%r8,%rcx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r13,%rcx,8), %xmm3
    vmulsd  (%r8,%rcx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rcx
    jmp     .Ltail

.Ltail_done:
    # horizontal reduce accA (ymm0 -> xmm0 scalar sum)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    # horizontal reduce accB (ymm1 -> xmm1 scalar sum)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # y[i] = alpha * accA + beta * accB
    movsd   (%rsp), %xmm2           # alpha
    mulsd   %xmm0, %xmm2
    movsd   8(%rsp), %xmm3          # beta
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9)            # store y[i]

    addq    $8, %r9                 # next y element
    leaq    (%r12,%r10,8), %r12     # A row pointer += n
    leaq    (%r13,%r10,8), %r13     # B row pointer += n
    incq    %rbx
    cmpq    %r10, %rbx
    jb      .Lrow

    vzeroupper
    addq    $16, %rsp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
