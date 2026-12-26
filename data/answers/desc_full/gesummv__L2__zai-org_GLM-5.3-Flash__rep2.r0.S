# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y);
#
# Computes: y = alpha*A*x + beta*B*x
#   A, B : n x n row-major matrices ((i,j) at i*n + j)
#   x, y : length-n vectors (y is pure output)
#   tmp  : length-n scratch (may be ignored)
#
# Strategy: process one row per iteration; simultaneously compute the two
# dot products  dotA = sum_j A[i][j]*x[j]  and  dotB = sum_j B[i][j]*x[j]
# with 4x4 vector accumulators each (16 doubles per inner-loop iteration),
# then horizontally reduce and combine: y[i] = alpha*dotA + beta*dotB.
#
# Uses AVX (256-bit); no AVX-512, no external calls.

    .text
    .globl  gesummv
    .type   gesummv, @function

    .p2align 4
gesummv:
    # System V: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp,
    #           r8=x, r9=y
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm14              # xmm14 = alpha
    vmovapd %xmm1, %xmm15              # xmm15 = beta
    movq    %rdi, %r12                 # r12  = n
    movq    %rsi, %rdi                 # rdi  = A row pointer
    movq    %rdx, %rsi                 # rsi  = B row pointer
    movq    %r8,  %r15                 # r15  = x base
    movq    %r9,  %rbp                 # rbp  = y write pointer
    movq    %rcx, %rbx                 # rbx  = tmp (unused scratch)
    movq    %rdi, %r13                 # r13  = rows remaining = n

.Lrow:
    # ---- zero accumulators: dotA in ymm0..3, dotB in ymm8..11 ----
    vxorpd  %ymm0,  %ymm0,  %ymm0
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11

    movq    %r15, %rdx                 # rdx = x pointer (this row)
    movq    %r12, %rcx                 # rcx = remaining elements = n

    # ---- main vector loop: 16 doubles per iteration ----
.Lvec:
    cmpq    $16, %rcx
    jb      .Ltail

    vmovupd 0(%rdx), %ymm4             # x[j..j+3]
    vmovupd 0(%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5        # A row * x
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 0(%rsi), %ymm5             # B row * x
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm8, %ymm8

    vmovupd 32(%rdx), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 32(%rsi), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm9, %ymm9

    vmovupd 64(%rdx), %ymm4
    vmovupd 64(%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd 64(%rsi), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm10, %ymm10

    vmovupd 96(%rdx), %ymm4
    vmovupd 96(%rdi), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd 96(%rsi), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm11, %ymm11

    addq    $128, %rdi
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rcx
    cmpq    $16, %rcx
    jae     .Lvec
    # fall through to tail

    # ---- tail: chunks of 4 doubles ----
.Ltail:
    cmpq    $4, %rcx
    jb      .Lscal
    vmovupd 0(%rdi), %ymm5
    vmulpd  0(%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 0(%rsi), %ymm6
    vmulpd  0(%rdx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm8, %ymm8
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Ltail

    # ---- scalar remainder: fewer than 4 elements ----
.Lscal:
    testq   %rcx, %rcx
    je      .Lhsum
    vmovsd  0(%rdx), %xmm4
    vmulsd  0(%rdi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  0(%rsi), %xmm5
    vmulsd  0(%rdx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Lscal

    # ---- horizontal sums: reduce 4x4 accumulators to scalars ----
.Lhsum:
    vaddpd  %ymm1,  %ymm0,  %ymm0
    vaddpd  %ymm2,  %ymm0,  %ymm0
    vaddpd  %ymm3,  %ymm0,  %ymm0      # ymm0 = [s0,s1,s2,s3] dotA partial
    vaddpd  %ymm9,  %ymm8,  %ymm8
    vaddpd  %ymm10, %ymm8,  %ymm8
    vaddpd  %ymm11, %ymm8,  %ymm8      # ymm8 = dotB partial

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # [s0+s2, s1+s3]
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0        # xmm0[0] = dotA

    vextractf128 $1, %ymm8, %xmm5
    vaddpd  %xmm5, %xmm8, %xmm8
    vpermilpd $1, %xmm8, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8        # xmm8[0] = dotB

    # ---- y[i] = alpha*dotA + beta*dotB ----
    vmulsd  %xmm14, %xmm0, %xmm0       # alpha * dotA
    vmulsd  %xmm15, %xmm8, %xmm8       # beta  * dotB
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rbp)
    addq    $8, %rbp

    # rdi/rsi have advanced by exactly 8*n bytes -> point at next row
    subq    $1, %r13
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
