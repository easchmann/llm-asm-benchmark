# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Computes: y = alpha*A*x + beta*B*x
#   A, B : n x n row-major matrices ((i,j) at i*n + j)
#   x, y : length-n vectors (y is pure output)
#   tmp  : length-n scratch (not required to be written)
#
# Strategy: one row per outer iteration; compute the two dot products
#   dotA = sum_j A[i][j]*x[j]   and   dotB = sum_j B[i][j]*x[j]
# simultaneously, then write y[i] = alpha*dotA + beta*dotB.
#
# Register map (System V entry):
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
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

    movq    %rdi, %r13                 # r13 = n   (saved first, before rdi is reused)
    movq    %rsi, %r12                 # r12 = A row pointer
    movq    %rdx, %rbx                 # rbx = B row pointer
    movq    %r8,  %r14                 # r14 = x base
    movq    %r9,  %rbp                 # rbp = y pointer
    movq    %r13, %r15                 # r15 = rows remaining

.Lrow:
    # ---- zero accumulators ----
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

    # ---- horizontal reduction: 2x2 accumulators -> scalar ----
.Lhsum:
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0        # dotA partial: [p0, p1]
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm5, %xmm0, %xmm0        # combine channel 0 with channel 1
    vpermilpd $1, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0        # xmm0[0] = dotA

    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2        # xmm2[0] = dotB
    vmovapd %xmm2, %xmm5               # restore dotB (clobbered lanes are fine)

    # ---- y[i] = alpha*dotA + beta*dotB ----
    vmulsd  %xmm10, %xmm0, %xmm0       # alpha * dotA
    vmulsd  %xmm11, %xmm5, %xmm5       # beta  * dotB
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rbp)
    addq    $8, %rbp

    # r12/rbx have advanced by exactly 8*n bytes this row -> next row start
    subq    $1, %r15
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq   %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
