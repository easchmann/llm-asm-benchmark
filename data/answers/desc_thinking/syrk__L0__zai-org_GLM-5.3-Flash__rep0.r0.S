# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C: n x n  row-major, only lower triangle (j <= i) updated.
# C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
    .text
    .globl syrk
    .p2align 4, 0x90
syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vmovapd %xmm0, %xmm15            # alpha
    vmovapd %xmm1, %xmm14            # beta

    # rbp = m & ~7   (elements covered by full 8-double blocks)
    # r11 = rbp * 8  (bytes covered by full blocks)
    # r13 = m * 8    (row stride of A in bytes)
    movq  %rsi, %rbp
    andq  $-8, %rbp
    movq  %rbp, %r11
    shlq  $3, %r11
    movq  %rsi, %r13
    shlq  $3, %r13

    xorl  %r8d, %r8d                 # i = 0
.Lrow:
    # r9 = C + i*n   (byte pointer already scaled by 8 via lea)
    movq  %r8, %rax
    imulq %rdi, %rax
    leaq  (%rdx,%rax,8), %r9         # row i of C
    # r10 = A + i*m
    movq  %r8, %rax
    imulq %rsi, %rax
    leaq  (%rcx,%rax,8), %r10        # row i of A
    movq  %rcx, %r12                 # row j pointer, starts at row 0
    xorl  %ebx, %ebx                 # j = 0

.Ljloop:
    vpxor  %xmm0, %xmm0, %xmm0       # vector accumulator 0 (zeroes full ymm0)
    vpxor  %xmm1, %xmm1, %xmm1       # vector accumulator 1
    vpxor  %xmm6, %xmm6, %xmm6       # scalar tail accumulator
    vmovsd (%r9,%rbx,8), %xmm7       # C[i,j]
    vmulsd %xmm14, %xmm7, %xmm7      # * beta

    xorl  %r14d, %r14d               # byte offset within the two A rows
    cmpq  %r11, %r14
    jae   .Ltail
.Lkloop:
    vmovupd (%r10,%r14), %ymm2       # A[i, k..k+3]
    vmulpd  (%r12,%r14), %ymm2, %ymm2 # * A[j, k..k+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r10,%r14), %ymm2     # A[i, k+4..k+7]
    vmulpd  32(%r12,%r14), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq  $64, %r14
    cmpq  %r11, %r14
    jb    .Lkloop

.Ltail:
    movq  %rbp, %r15                 # first remainder element index
.Ltloop:
    cmpq  %rsi, %r15
    jae   .Lcombine
    vmovsd (%r10,%r15,8), %xmm4      # A[i,k]
    vmulsd (%r12,%r15,8), %xmm4, %xmm4 # * A[j,k]
    addsd  %xmm4, %xmm6
    incq  %r15
    jmp   .Ltloop

.Lcombine:
    vaddpd %ymm1, %ymm0, %ymm0       # combine the two accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0       # {t0+t2, t1+t3}
    vhaddpd %xmm0, %xmm0, %xmm0      # horizontal sum in low lane
    addsd  %xmm6, %xmm0              # add scalar tail part
    mulsd  %xmm15, %xmm0             # * alpha
    addsd  %xmm7, %xmm0              # + beta*C[i,j]
    vmovsd %xmm0, (%r9,%rbx,8)       # store C[i,j] (only j <= i ever reach here)

    addq  %r13, %r12                 # advance Ajp to row j+1
    incq  %rbx
    cmpq  %r8, %rbx                  # j <= i ?
    jbe   .Ljloop

    incq  %r8
    cmpq  %rdi, %r8                  # i < n ?
    jl    .Lrow

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
