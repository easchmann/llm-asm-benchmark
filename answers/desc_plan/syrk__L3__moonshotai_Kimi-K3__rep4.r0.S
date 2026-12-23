# syrk: lower-triangle rank-k update
#   void syrk(long n, long m, double alpha, double beta,
#             double *C, const double *A)
#
#   For 0 <= j <= i < n:
#       C[i][j] = alpha * dot(A[i][:], A[j][:], m) + beta * C[i][j]
#   Entries of C with j > i are never touched.
#
# System V AMD64 arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register use after prologue:
#   rbx = i                r12 = A_i = &A[i][0]
#   rbp = j                r13 = A_j = &A[j][0]
#   r14 = C_i = &C[i][0]   r15 = sA = 8*m  (A row stride, bytes)
#   r11 = sC = 8*n         r10 = mv8 = m & -8
#   r8  = k
#   xmm8 = alpha, xmm9 = beta
#   ymm0/ymm1 = dot-product accumulators, ymm2-ymm5 load temps

    .text
    .globl  syrk
    .type   syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm8            # alpha
    vmovapd %xmm1, %xmm9            # beta

    leaq    0(,%rsi,8), %r15        # sA = 8*m
    leaq    0(,%rdi,8), %r11        # sC = 8*n

    movq    %rsi, %r10
    andq    $-8, %r10               # mv8 = m rounded down to multiple of 8

    xorl    %ebx, %ebx              # i = 0
    movq    %rcx, %r12              # A_i = A
    movq    %rdx, %r14              # C_i = C

.Louter:
    xorl    %ebp, %ebp              # j = 0
    movq    %rcx, %r13              # A_j = A

.Lmiddle:
    # ---- dot product A[i][:] . A[j][:] over k = 0..m-1 ----
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1 = 0
    xorl    %r8d, %r8d              # k = 0

    cmpq    %r10, %r8
    jge     .Ldone8
.Lloop8:                            # 8 doubles per iteration, 2 accumulators
    vmovupd (%r12,%r8,8), %ymm2
    vmovupd (%r13,%r8,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r12,%r8,8), %ymm4
    vmovupd 32(%r13,%r8,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $8, %r8
    cmpq    %r10, %r8
    jl      .Lloop8
.Ldone8:

    testq   $4, %rsi                # one 4-wide step iff bit 2 of m set
    jz      .Lno4
    vmovupd (%r12,%r8,8), %ymm2
    vmovupd (%r13,%r8,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r8
.Lno4:

    # horizontal reduction to scalar in xmm0
    vaddpd      %ymm1, %ymm0, %ymm0     # acc0 + acc1
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd      %xmm1, %xmm0, %xmm0     # two partial sums in lanes 0,1
    vunpckhpd   %xmm0, %xmm0, %xmm1     # lane 1 into xmm1 low
    vaddsd      %xmm1, %xmm0, %xmm0     # dot in xmm0 low

    cmpq    %rsi, %r8               # scalar tail: m & 3 iterations
    jge     .Ltaildone
.Ltail:
    vmovsd  (%r12,%r8,8), %xmm2
    vmovsd  (%r13,%r8,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r8
    cmpq    %rsi, %r8
    jl      .Ltail
.Ltaildone:

    # ---- C[i][j] = alpha * dot + beta * C[i][j] ----
    vmulsd  %xmm8, %xmm0, %xmm0         # alpha * dot
    vmovsd  (%r14,%rbp,8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1         # beta * C[i][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rbp,8)

    incq    %rbp                        # j++
    addq    %r15, %r13                  # A_j += sA
    cmpq    %rbx, %rbp                  # while j <= i
    jle     .Lmiddle

    incq    %rbx                        # i++
    addq    %r15, %r12                  # A_i += sA
    addq    %r11, %r14                  # C_i += sC
    cmpq    %rdi, %rbx                  # while i < n
    jl      .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
