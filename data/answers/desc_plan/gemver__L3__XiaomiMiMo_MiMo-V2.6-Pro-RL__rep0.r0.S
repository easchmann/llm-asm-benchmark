    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV ABI entry state:
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta,
#   %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
#   8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
#
# Register roles:
#   %rdi n | %rsi A | %rbx row stride (8*n) | %rbp row index i
#   %r12 w | %r13 x | %r14 y | %r15 z
#   %rax running row pointer | %r10 element index j | %r11 vector limit
#   ymm0 = [alpha]*4 | ymm1 = [beta]*4

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r12              # w
    movq    64(%rsp), %r13              # x
    movq    72(%rsp), %r14              # y
    movq    80(%rsp), %r15              # z

    # broadcast alpha and beta (AVX only: vmovddup + vinsertf128)
    vmovddup    %xmm0, %xmm0            # [alpha, alpha]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0 # [alpha]*4
    vmovddup    %xmm1, %xmm1            # [beta, beta]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 # [beta]*4

    leaq    (,%rdi,8), %rbx             # R = 8*n (row stride in bytes)
    movq    %rdi, %r11
    andq    $-4, %r11                   # n4 = n & ~3

# -----------------------------------------------------------------
# Phase A: per row i
#   for j: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
#          x[j] = x[j] + (beta * A[i][j]) * y[i]
# -----------------------------------------------------------------
    xorq    %rbp, %rbp                  # i = 0
    movq    %rsi, %rax                  # pA = A
.LrowA:
    cmpq    %rdi, %rbp
    jge     .LphaseB

    vbroadcastsd (%rdx,%rbp,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%rbp,8),  %ymm3   # u2[i]
    vbroadcastsd (%r14,%rbp,8), %ymm4   # y[i]

    xorq    %r10, %r10                  # j = 0
.LvecA:
    cmpq    %r11, %r10
    jge     .LtailA

    vmovupd (%rax,%r10,8), %ymm5        # A chunk
    vmovupd (%rcx,%r10,8), %ymm6        # v1 chunk
    vmulpd  %ymm2, %ymm6, %ymm6         # u1[i]*v1[j..]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd (%r9,%r10,8), %ymm6         # v2 chunk
    vmulpd  %ymm3, %ymm6, %ymm6         # u2[i]*v2[j..]
    vaddpd  %ymm6, %ymm5, %ymm5         # updated A
    vmovupd %ymm5, (%rax,%r10,8)        # store it back

    vmulpd  %ymm1, %ymm5, %ymm6         # beta * A_upd
    vmulpd  %ymm4, %ymm6, %ymm6         # * y[i]
    vaddpd  (%r13,%r10,8), %ymm6, %ymm7 # x[j..] + t
    vmovupd %ymm7, (%r13,%r10,8)

    addq    $4, %r10
    jmp     .LvecA

.LtailA:
    cmpq    %rdi, %r10
    jge     .LnextRow
    vmovsd  (%rax,%r10,8), %xmm5
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm6 # u1[i]*v1[j]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  (%r9,%r10,8), %xmm3, %xmm6  # u2[i]*v2[j]
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rax,%r10,8)

    vmulsd  %xmm1, %xmm5, %xmm6         # beta * A_upd
    vmulsd  %xmm4, %xmm6, %xmm6         # * y[i]
    vaddsd  (%r13,%r10,8), %xmm6, %xmm7
    vmovsd  %xmm7, (%r13,%r10,8)

    addq    $1, %r10
    jmp     .LtailA

.LnextRow:
    addq    %rbx, %rax                  # pA += R
    addq    $1, %rbp
    jmp     .LrowA

# -----------------------------------------------------------------
# Phase B: x[j] = x[j] + z[j]  for every j
# -----------------------------------------------------------------
.LphaseB:
    xorq    %r10, %r10
.LvecB:
    cmpq    %r11, %r10
    jge     .LtailB
    vmovupd (%r13,%r10,8), %ymm5
    vaddpd  (%r15,%r10,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%r10,8)
    addq    $4, %r10
    jmp     .LvecB
.LtailB:
    cmpq    %rdi, %r10
    jge     .LphaseC
    vmovsd  (%r13,%r10,8), %xmm5
    vaddsd  (%r15,%r10,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r10,8)
    addq    $1, %r10
    jmp     .LtailB

# -----------------------------------------------------------------
# Phase C: per row i
#   w[i] = w[i] + sum_j (alpha * A[i][j]) * x[j]
# -----------------------------------------------------------------
.LphaseC:
    movq    %rdi, %r11
    andq    $-8, %r11                   # n8 = n & ~7
    xorq    %rbp, %rbp                  # i = 0
    movq    %rsi, %rax                  # pA = A

.LrowC:
    cmpq    %rdi, %rbp
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2         # acc0 (8-wide, first chunk)
    vxorpd  %ymm3, %ymm3, %ymm3         # acc1 (8-wide, second chunk)
    vxorpd  %ymm4, %ymm4, %ymm4         # acc2 (4-wide step)

    xorq    %r10, %r10                  # j = 0
.LvecC:
    cmpq    %r11, %r10
    jge     .LfourC

    vmovupd (%rax,%r10,8), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6         # alpha * A
    vmulpd  (%r13,%r10,8), %ymm6, %ymm6 # * x
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 32(%rax,%r10,8), %ymm7
    vmulpd  %ymm0, %ymm7, %ymm7
    vmulpd  32(%r13,%r10,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $8, %r10
    jmp     .LvecC

.LfourC:                                # one 4-element step if it fits
    leaq    4(%r10), %rcx
    cmpq    %rdi, %rcx
    jg      .LstartTailC
    vmovupd (%rax,%r10,8), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmulpd  (%r13,%r10,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    addq    $4, %r10

.LstartTailC:
    vxorpd  %ymm5, %ymm5, %ymm5         # scalar tail accumulator
.LtailC:
    cmpq    %rdi, %r10
    jge     .LreduceC
    vmovsd  (%rax,%r10,8), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6         # alpha * A
    vmulsd  (%r13,%r10,8), %xmm6, %xmm6 # * x
    vaddsd  %xmm6, %xmm5, %xmm5
    addq    $1, %r10
    jmp     .LtailC

.LreduceC:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4

    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # lane 0 = full vector sum
    vaddsd  %xmm5, %xmm2, %xmm2         # + scalar tail
    vaddsd  (%r12,%rbp,8), %xmm2, %xmm2 # + w[i]
    vmovsd  %xmm2, (%r12,%rbp,8)

    addq    %rbx, %rax                  # pA += R
    addq    $1, %rbp
    jmp     .LrowC

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
