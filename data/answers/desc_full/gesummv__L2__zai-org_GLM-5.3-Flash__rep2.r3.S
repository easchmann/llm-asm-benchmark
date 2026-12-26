# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Computes: y = alpha*A*x + beta*B*x
#
# One row per outer iteration; compute the two dot products
#   dotA = sum_j A[i][j]*x[j]   and   dotB = sum_j B[i][j]*x[j]
# simultaneously with 4-wide accumulators, then write
#   y[i] = alpha*dotA + beta*dotB.
# The scratch buffer tmp is not needed with this formulation, so
# it simply goes unused (its final contents are not checked).
#
# Register map (System V entry):
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
#
# Internal:
#   r12 = current A row pointer (advances 8*n bytes per row)
#   rbx = current B row pointer (advances 8*n bytes per row)
#   r13 = n (constant)
#   r14 = x base pointer (constant)
#   r15 = rows remaining
#   rbp = y write pointer (advances 8 bytes per row)
#   r10 = x pointer (reset to r14 each row)
#   rax = elements remaining in this row
#   ymm0/ymm1 = dotA accumulators, ymm2/ymm3 = dotB accumulators
#   ymm4/ymm5 = temporaries
#   xmm10 = alpha, xmm11 = beta

    .text
    .globl  gesummv
    .type   gesummv, @function

    .p2align 4
gesummv:
    vmovapd %xmm0, %xmm10              # xmm10 = alpha
    vmovapd %xmm1, %xmm11              # xmm11 = beta

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13                 # r13 = n (saved before rdi is clobbered)
    movq    %rsi, %r12                 # r12 = A row pointer
    movq    %rdx, %rbx                 # rbx = B row pointer
    movq    %r8,  %r14                 # r14 = x base
    movq    %r9,  %rbp                 # rbp = y pointer
    movq    %r13, %r15                 # r15 = rows remaining

.Lrow:
    # ---- zero the four accumulators ----
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r14, %r10                 # r10 = x pointer (this row)
    movq    %r13, %rax                 # rax = elements remaining

    # ---- main vector loop: 8 doubles per iteration ----
.Lvec:
    cmpq    $8, %rax
    jb      .Ltail4

    vmovupd 0(%r10), %ymm4             # x[k..k+3]
    vmovupd 0(%r12), %ymm5             # A row
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 0(%rbx), %ymm5             # B row
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 32(%r10), %ymm4            # x[k+4..k+7]
    vmovupd 32(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 32(%rbx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $64, %r10
    addq    $64, %r12
    addq    $64, %rbx
    subq    $8, %rax
    jnz     .Lvec                      # when rax hits 0, fall through

    # ---- tail: chunks of 4 doubles ----
.Ltail4:
    cmpq    $4, %rax
    jb      .Ltail1
    vmovupd 0(%r10), %ymm4
    vmulpd  0(%r12), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 0(%rbx), %ymm5
    vmulpd  0(%r10), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $32, %r10
    addq    $32, %r12
    addq    $32, %rbx
    subq    $4, %rax
    jnz     .Ltail4                    # when 0, fall through to scalar part

    # ---- scalar remainder: fewer than 4 elements ----
.Ltail1:
    testq   %rax, %rax
    je      .Lhsum
.Lsloop:
    vmovsd  0(%r10), %xmm4
    vmulsd  0(%r12), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  0(%rbx), %xmm5
    vmulsd  0(%r10), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    addq    $8, %r10
    addq    $8, %r12
    addq    $8, %rbx
    subq    $1, %rax
    jne     .Lsloop

    # ---- horizontal reduction ----
.Lhsum:
    # dotA = sum of all 4 lanes of ymm0 + all 4 lanes of ymm1
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0        # lane0 = s0+s2, lane1 = s1+s3
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1        # lane0 = s0'+s2', lane1 = s1'+s3'
    vaddpd  %xmm1, %xmm0, %xmm0        # both lanes now hold the full sum
    vpermilpd $1, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0        # xmm0 lane0 = dotA

    # dotB = sum of all 4 lanes of ymm2 + all 4 lanes of ymm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2        # xmm2 lane0 = dotB

    # ---- y[i] = alpha*dotA + beta*dotB ----
    vmulsd  %xmm10, %xmm0, %xmm0       # alpha * dotA
    vmulsd  %xmm11, %xmm2, %xmm2       # beta  * dotB
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rbp)
    addq    $8, %rbp

    # r12/rbx have advanced by exactly 8*n bytes this row -> next row start
    subq    $1, %r15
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
