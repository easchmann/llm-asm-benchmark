# gemver -- x86-64 GNU assembler (AT&T), System V ABI, AVX + AVX2 + FMA3
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Phases:
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * sum_j A[j][i]*y[j]      (interchanged j-outer:
#                                                 contiguous access on A's rows)
#   3) x[i]    += z[i]
#   4) w[i]    += alpha * sum_j A[i][j]*x[j]
#
# Note: in phase 4 the x[j..j+3] values must be multiplied element-wise with
# A[i][j..j+3] (NOT broadcast -- a broadcast would multiply every row element
# by the same x[j], which is wrong). Fixed here by loading x vectorially.

    .text
    .globl gemver
    .type gemver, @function
gemver:
    # --- prologue -----------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15                     # 48 bytes of saved regs
    subq    $32, %rsp                # local frame:
                                     #   0(%rsp)  : alpha
                                     #   8(%rsp)  : beta
                                     #  16(%rsp)  : scratch for broadcasts
                                     # stack args now at 88/96/104/112(%rsp)

    # stash scalars (kept in xmm4/xmm5; memory copies are backing storage)
    vmovsd  %xmm0, (%rsp)            # alpha
    vmovsd  %xmm1, 8(%rsp)           # beta
    vmovapd %xmm0, %xmm4             # alpha scalar
    vmovapd %xmm1, %xmm5             # beta scalar

    # --- register assignment ------------------------------------------------
    movq    %rsi, %r11               # A base
    movq    %rdx, %rbx               # u1
    movq    %rcx, %r12               # v1
    movq    %r8,  %r13               # u2
    movq    %r9,  %r14               # v2
    movq    %rdi, %r10               # n
    movq    88(%rsp), %rbp           # w
    movq    96(%rsp), %r15           # x

# ==========================================================================
# PHASE 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
# ==========================================================================
    xorl    %edi, %edi               # i = 0
.Lp1:
    movq    %rdi, %rax
    imulq   %r10, %rax               # i * n
    leaq    (%r11,%rax,8), %rsi      # row base A + i*n*8
    vbroadcastsd (%rbx,%rdi,8), %ymm0   # u1[i]
    vbroadcastsd (%r13,%rdi,8), %ymm1   # u2[i]

    # vector inner loop over j, 4 doubles per iteration
    movq    %r10, %rcx
    shrq    $2, %rcx                 # n >> 2 vectors
    xorl    %edx, %edx               # byte offset
    testq   %rcx, %rcx
    je      .Lp1tail
.Lp1v:
    vmovupd (%rsi,%rdx), %ymm2       # A row vector
    vmovupd (%r12,%rdx), %ymm3       # v1[j..j+3]
    vfmadd231pd %ymm3, %ymm0, %ymm2  # A += u1[i]*v1
    vmovupd (%r14,%rdx), %ymm3       # v2[j..j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm2  # A += u2[i]*v2
    vmovupd %ymm2, (%rsi,%rdx)
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lp1v

.Lp1tail:
    # scalar tail: j = 4*(n>>2) .. n-1
    movq    %r10, %rcx
    andq    $-4, %rcx
    cmpq    %r10, %rcx
    jae     .Lp1done
.Lp1t:
    vmovsd  (%r12,%rcx,8), %xmm3     # v1[j]
    vmulsd  %xmm0, %xmm3, %xmm3      # u1[i]*v1[j]
    vmovsd  (%r14,%rcx,8), %xmm6     # v2[j]
    vmulsd  %xmm1, %xmm6, %xmm6      # u2[i]*v2[j]
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  (%rsi,%rcx,8), %xmm2     # A[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2      # + products
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lp1t
.Lp1done:
    incq    %rdi
    cmpq    %r10, %rdi
    jb      .Lp1

# ==========================================================================
# PHASE 2: x[i] += beta * sum_j A[j*n+i] * y[j]
# Interchanged: for each j, add beta*y[j]*A[j][:] into the whole x vector.
# Term-by-term order over j is preserved, so FP results match the original.
# ==========================================================================
    movq    104(%rsp), %r9           # y
    xorl    %edi, %edi               # j = 0
.Lp2:
    vmovsd  (%r9,%rdi,8), %xmm2      # y[j]
    vmulsd  %xmm5, %xmm2, %xmm2      # beta * y[j]
    vmovsd  %xmm2, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm2     # broadcast beta*y[j]

    movq    %rdi, %rax
    imulq   %r10, %rax               # j * n
    leaq    (%r11,%rax,8), %rsi      # row base A + j*n*8

    movq    %r10, %rcx
    shrq    $2, %rcx
    xorl    %edx, %edx
    testq   %rcx, %rcx
    je      .Lp2tail
.Lp2v:
    vmovupd (%r15,%rdx), %ymm3       # x[i..i+3]
    vfmadd231pd (%rsi,%rdx), %ymm2, %ymm3   # x += (beta*y[j]) * A[j][i..]
    vmovupd %ymm3, (%r15,%rdx)
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lp2v

.Lp2tail:
    movq    %r10, %rcx
    andq    $-4, %rcx
    cmpq    %r10, %rcx
    jae     .Lp2done
.Lp2t:
    vmovsd  (%r15,%rcx,8), %xmm3     # x[i]
    vmulsd  (%rsi,%rcx,8), %xmm2, %xmm6   # (beta*y[j]) * A[j][i]
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%rcx,8)
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lp2t
.Lp2done:
    incq    %rdi
    cmpq    %r10, %rdi
    jb      .Lp2

# ==========================================================================
# PHASE 3: x[i] += z[i]
# ==========================================================================
    movq    112(%rsp), %r8           # z
    movq    %r10, %rcx
    shrq    $2, %rcx
    xorl    %edx, %edx
    testq   %rcx, %rcx
    je      .Lp3tail
.Lp3v:
    vmovupd (%r15,%rdx), %ymm0
    vaddpd  (%r8,%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rdx)
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lp3v
.Lp3tail:
    movq    %r10, %rcx
    andq    $-4, %rcx
    cmpq    %r10, %rcx
    jae     .Lp3done
.Lp3t:
    vmovsd  (%r15,%rcx,8), %xmm0
    vaddsd  (%r8,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rcx,8)
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lp3t
.Lp3done:

# ==========================================================================
# PHASE 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
# Vector accumulator over the row (element-wise x, NOT broadcast),
# then horizontal reduction + scalar tail, then scale by alpha, update w[i].
# ==========================================================================
    xorl    %edi, %edi               # i = 0
.Lp4:
    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator = 0
    movq    %rdi, %rax
    imulq   %r10, %rax               # i * n
    leaq    (%r11,%rax,8), %rsi      # row base A + i*n*8

    movq    %r10, %rcx
    shrq    $2, %rcx
    xorl    %edx, %edx
    testq   %rcx, %rcx
    je      .Lp4tail
.Lp4v:
    vmovupd (%r15,%rdx), %ymm2       # x[j..j+3] element-wise (no broadcast!)
    vfmadd231pd (%rsi,%rdx), %ymm2, %ymm0   # acc += A[i][j..] * x[j..]
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lp4v

.Lp4tail:
    vxorpd  %xmm6, %xmm6, %xmm6      # scalar tail accumulator = 0
    movq    %r10, %rcx
    andq    $-4, %rcx
    cmpq    %r10, %rcx
    jae     .Lp4fin
.Lp4t:
    vmovsd  (%rsi,%rcx,8), %xmm1     # A[i][j]
    vmulsd  (%r15,%rcx,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm6, %xmm6
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lp4t
.Lp4fin:
    # horizontal reduction: lanes 0..3 plus the scalar tail sum
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [a2, a3]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1    # xmm1 = [a1+a3, a1+a3]
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 low lane = full 4-lane sum
    vaddsd  %xmm6, %xmm0, %xmm0      # + scalar tail products
    vmulsd  %xmm4, %xmm0, %xmm0      # * alpha
    vaddsd  (%rbp,%rdi,8), %xmm0, %xmm0   # + w[i]
    vmovsd  %xmm0, (%rbp,%rdi,8)     # store w[i]
    incq    %rdi
    cmpq    %r10, %rdi
    jb      .Lp4

# ==========================================================================
# epilogue
# ==========================================================================
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
