# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: w, x, y, z (9th..12th arguments)

    .text
    .globl gemver
    .type  gemver, @function
    .p2align 4
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack arguments: return address at entry rsp, +8 per pushed register
    movq  48(%rsp), %r14                 # w
    movq  56(%rsp), %r15                 # x
    movq  64(%rsp), %r12                 # y
    movq  72(%rsp), %r13                 # z

    vmovapd %xmm0, %xmm11                # alpha
    vmovapd %xmm1, %xmm10                # beta

# ---------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   For each row i, broadcast u1[i] and u2[i], walk the row in vectors.
# ---------------------------------------------------------------------
    xorl  %r10d, %r10d                   # i = 0
.Lp1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm8    # u1[i]
    vbroadcastsd (%r8,%r10,8),  %ymm9    # u2[i]

    movq  %r10, %rax
    imulq %rdi, %rax                     # i*n
    shlq  $3, %rax
    addq  %rsi, %rax                     # &A[i*n]

    movq  %rdi, %rbx
    andq  $-4, %rbx                      # vector bound = n - n%4
    xorl  %r11d, %r11d                   # j = 0
    testq %rbx, %rbx                     # skip vector loop if bound == 0
    jz    .Lp1_tail
.Lp1_vec:
    vmovupd (%rcx,%r11,8), %ymm0         # v1[j..j+3]
    vmulpd  %ymm0, %ymm8, %ymm0          # u1[i]*v1[j..]
    vmovupd (%r9,%r11,8),  %ymm1         # v2[j..j+3]
    vmulpd  %ymm1, %ymm9, %ymm1          # u2[i]*v2[j..]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rax,%r11,8), %ymm0, %ymm0  # + A[i][j..]
    vmovupd %ymm0, (%rax,%r11,8)
    addq  $4, %r11
    cmpq  %rbx, %r11
    jb    .Lp1_vec
.Lp1_tail:
    cmpq  %rdi, %r11
    jae   .Lp1_next
    vmovsd (%rcx,%r11,8), %xmm0          # v1[j]
    vmulsd %xmm0, %xmm8, %xmm0           # u1[i]*v1[j]
    vmovsd (%r9,%r11,8),  %xmm1          # v2[j]
    vmulsd %xmm1, %xmm9, %xmm1           # u2[i]*v2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd (%rax,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rax,%r11,8)
    incq  %r11
    jmp   .Lp1_tail
.Lp1_next:
    incq  %r10
    cmpq  %rdi, %r10
    jb    .Lp1_row

# ---------------------------------------------------------------------
# Phase 2: x[i] += beta * A[j][i] * y[j]
#   Loop over j outer, vectorize over the contiguous row j of A and x.
#   For each i the additions still occur in increasing j order, so the
#   floating-point accumulation order matches the reference loop nest.
# ---------------------------------------------------------------------
    movq  %rdi, %rbx
    andq  $-4, %rbx
    xorl  %r10d, %r10d                   # j = 0
.Lp2_j:
    vmulsd       (%r12,%r10,8), %xmm10, %xmm1   # beta * y[j]
    vbroadcastsd %xmm1, %ymm1

    movq  %r10, %rax
    imulq %rdi, %rax
    shlq  $3, %rax
    addq  %rsi, %rax                     # &A[j*n]

    xorl  %r11d, %r11d                   # i = 0
    testq %rbx, %rbx
    jz    .Lp2_tail
.Lp2_vec:
    vmulpd (%rax,%r11,8), %ymm1, %ymm0   # s * A[j][i..i+3]
    vaddpd (%r15,%r11,8), %ymm0, %ymm0   # + x[i..i+3]
    vmovupd %ymm0, (%r15,%r11,8)
    addq  $4, %r11
    cmpq  %rbx, %r11
    jb    .Lp2_vec
.Lp2_tail:
    cmpq  %rdi, %r11
    jae   .Lp2_next
    vmulsd (%rax,%r11,8), %xmm1, %xmm0
    vaddsd (%r15,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r11,8)
    incq  %r11
    jmp   .Lp2_tail
.Lp2_next:
    incq  %r10
    cmpq  %rdi, %r10
    jb    .Lp2_j

# ---------------------------------------------------------------------
# Phase 3: x[i] += z[i]
# ---------------------------------------------------------------------
    movq  %rdi, %rbx
    andq  $-4, %rbx
    xorl  %eax, %eax                     # i = 0
    testq %rbx, %rbx
    jz    .Lp3_tail0
.Lp3_vec:
    vmovupd (%r15,%rax,8), %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq  $4, %rax
    cmpq  %rbx, %rax
    jb    .Lp3_vec
.Lp3_tail0:
    movq  %rax, %r11
.Lp3_tail:
    cmpq  %rdi, %r11
    jae   .Lp4_start
    vmovsd (%r15,%r11,8), %xmm0
    vaddsd (%r13,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r11,8)
    incq  %r11
    jmp   .Lp3_tail

# ---------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
#   Rows of A are contiguous; 4-wide vector reduction with a scalar
#   tail, horizontal sum at the end of each row.
# ---------------------------------------------------------------------
.Lp4_start:
    xorl  %r10d, %r10d                   # i = 0
.Lp4_row:
    movq  %r10, %rax
    imulq %rdi, %rax
    shlq  $3, %rax
    addq  %rsi, %rax                     # &A[i*n]

    vxorpd %ymm4, %ymm4, %ymm4           # vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5           # scalar tail accumulator
    movq  %rdi, %rbx
    andq  $-4, %rbx
    xorl  %r11d, %r11d                   # j = 0
    testq %rbx, %rbx
    jz    .Lp4_tail
.Lp4_vec:
    vmovupd (%rax,%r11,8), %ymm0         # A[i][j..j+3]
    vmulpd  (%r15,%r11,8), %ymm0, %ymm0  # * x[j..j+3]
    vaddpd  %ymm0, %ymm4, %ymm4
    addq  $4, %r11
    cmpq  %rbx, %r11
    jb    .Lp4_vec

.Lp4_tail:
    cmpq  %rdi, %r11
    jae   .Lp4_hsum
    vmovsd (%rax,%r11,8), %xmm0          # A[i][j]
    vmulsd (%r15,%r11,8), %xmm0, %xmm0   # * x[j]
    vaddsd %xmm0, %xmm5, %xmm5
    incq  %r11
    jmp   .Lp4_tail

.Lp4_hsum:
    vextractf128 $1, %ymm4, %xmm1        # high half of vector accumulator
    vaddpd   %xmm4, %xmm1, %xmm1         # pair lanes 0/2 and 1/3
    vunpckhpd %xmm1, %xmm1, %xmm2        # duplicate high lane
    vaddsd   %xmm2, %xmm1, %xmm1         # complete horizontal sum
    vaddsd   %xmm1, %xmm5, %xmm1         # add scalar tail sum
    vmulsd   %xmm11, %xmm1, %xmm1        # * alpha
    vaddsd   (%r14,%r10,8), %xmm1, %xmm1 # + w[i]
    vmovsd   %xmm1, (%r14,%r10,8)

    incq  %r10
    cmpq  %rdi, %r10
    jb    .Lp4_row

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size gemver, .-gemver
