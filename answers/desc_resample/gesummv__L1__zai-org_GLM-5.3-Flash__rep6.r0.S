# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# for each row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = sum_j B[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * y[i]
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX (256-bit) with xmm tail handling; no FMA, no AVX-512, no calls.

    .text
    .globl  gesummv
    .type   gesummv, @function

# Register assignment (System V):
#   rdi   = n
#   xmm0  = alpha
#   xmm1  = beta
#   rsi   = A
#   rdx   = B
#   rcx   = tmp (walking, +8 per row)
#   r8    = x (base, restored every row)
#   r9    = y (walking, +8 per row)
#   r10   = i (row counter)
#   rbx   = walking pointer into current row of A
#   r12   = walking pointer into current row of B
#   r13   = walking pointer into x
#   rax   = scratch / vector element countdown
#   ymm2  = accumulator for A-dot
#   ymm3  = accumulator for B-dot
#   ymm4/ymm5, xmm4/xmm5 = scratch

gesummv:
    push    %rbx
    push    %r12
    push    %r13

    xorl    %r10d, %r10d            # i = 0
.Lrow_loop:
    # rbx = A + i*n, r12 = B + i*n, r13 = x
    movq    %r10, %rax
    imulq   %rdi, %rax              # rax = i * n
    shlq    $3, %rax                # byte offset = i * n * 8
    leaq    (%rsi,%rax), %rbx       # row A
    leaq    (%rdx,%rax), %r12       # row B
    movq    %r8, %r13               # x starts at element 0 for every row

    vxorpd  %ymm2, %ymm2, %ymm2     # accA = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # accB = 0

    # vector body: process 4 doubles at a time
    movq    %rdi, %rax
    andq    $-4, %rax               # n4 = n & ~3
    jz      .Lscalar
.Lvec_loop:
    vmovupd (%r13), %ymm4           # x[j..j+3]
    vmulpd  (%rbx), %ymm4, %ymm5    # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%r12), %ymm4, %ymm5    # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $32, %rbx
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rax
    jne     .Lvec_loop

.Lscalar:
    # Consolidate the two upper lanes into the lower 128 bits.
    # (VEX.128 instructions zero the upper half of the destination, so this
    # must happen before any xmm accumulation below. Harmless if the vector
    # body never ran: accumulators are zero.)
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2     # xmm2 = (a0+a2, a1+a3)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3     # xmm3 = (b0+b2, b1+b3)

    # scalar tail: remaining (n & 3) elements
    movq    %rdi, %rax
    andq    $3, %rax
    jz      .Lcombine
.Lscal_loop:
    vmovsd  (%r13), %xmm4           # x[j]
    vmulpd  (%rbx), %xmm4, %xmm5    # A[i][j] * x[j]
    vaddpd  %xmm5, %xmm2, %xmm2
    vmulpd  (%r12), %xmm4, %xmm5    # B[i][j] * x[j]
    vaddpd  %xmm5, %xmm3, %xmm3
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    decq    %rax
    jne     .Lscal_loop

.Lcombine:
    # horizontal sums
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # xmm2[0] = sumA = sum_j A[i][j]*x[j]
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # xmm3[0] = sumB = sum_j B[i][j]*x[j]

    vmovsd  %xmm2, (%rcx)           # tmp[i] = sumA
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * sumB
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)            # y[i] = alpha*tmp[i] + beta*sumB

    addq    $8, %rcx
    addq    $8, %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
