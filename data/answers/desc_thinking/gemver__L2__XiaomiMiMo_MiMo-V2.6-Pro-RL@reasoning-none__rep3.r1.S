# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# A = A + u1 v1^T + u2 v2^T
# x = x + beta * A^T * y + z
# w = w + alpha * A * x

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                    # -8(%rbp)
    pushq   %r12                    # -16(%rbp)
    pushq   %r13                    # -24(%rbp)
    pushq   %r14                    # -32(%rbp)
    pushq   %r15                    # -40(%rbp)
    subq    $136, %rsp              # scratch + keep rsp 16-byte aligned

    # --- Save all arguments into non-overlapping stack slots (below -40(%rbp)) ---
    movq    %rdi, -48(%rbp)         # n
    movq    %rsi, -56(%rbp)         # A
    movq    %rdx, -64(%rbp)         # u1
    movq    %rcx, -72(%rbp)         # v1
    movq    %r8,  -80(%rbp)         # u2
    movq    %r9,  -88(%rbp)         # v2
    movq    16(%rbp), %rax          # w
    movq    %rax, -96(%rbp)
    movq    24(%rbp), %rax          # x
    movq    %rax, -104(%rbp)
    movq    32(%rbp), %rax          # y
    movq    %rax, -112(%rbp)
    movq    40(%rbp), %rax          # z
    movq    %rax, -120(%rbp)
    vmovsd  %xmm0, -128(%rbp)       # alpha
    vmovsd  %xmm1, -136(%rbp)       # beta

    movq    -48(%rbp), %rdi         # n  (kept in %rdi for step 1 / reloads)
    testq   %rdi, %rdi
    jle     .Ldone

# ======================================================================
# Step 1:  A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
# ======================================================================
    xorq    %r12, %r12              # i
.Ls1_i:
    cmpq    %rdi, %r12
    jge     .Ls1_end

    # Row base: A + (i*n)*8
    movq    %r12, %rax
    imulq   %rdi, %rax
    movq    -56(%rbp), %r13
    leaq    (%r13, %rax, 8), %r13   # &A[i*n]

    # scalar u1[i], u2[i]
    movq    -64(%rbp), %rax
    vmovsd  (%rax, %r12, 8), %xmm6  # u1_i
    movq    -80(%rbp), %rax
    vmovsd  (%rax, %r12, 8), %xmm7  # u2_i

    # broadcast
    vbroadcastsd %xmm6, %ymm0       # all lanes = u1_i
    vbroadcastsd %xmm7, %ymm1       # all lanes = u2_i

    # j ranges: vector 0..(n&~3)-1, scalar (n&~3)..n-1
    movq    %rdi, %r15
    andq    $-4, %r15
    xorq    %rbx, %rbx

.Ls1_vec:
    cmpq    %r15, %rbx
    jge     .Ls1_scal
    movq    -72(%rbp), %r8          # v1
    vmovupd (%r8, %rbx, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2     # u1_i * v1[j..j+3]
    movq    -88(%rbp), %r10         # v2
    vmovupd (%r10, %rbx, 8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3     # u2_i * v2[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r13, %rbx, 8), %ymm3, %ymm2
    vmovupd %ymm2, (%r13, %rbx, 8)
    addq    $4, %rbx
    jmp     .Ls1_vec

.Ls1_scal:
    cmpq    %rdi, %rbx
    jge     .Ls1_next_i
    movq    -72(%rbp), %r8
    vmovsd  (%r8, %rbx, 8), %xmm2
    vmulsd  %xmm6, %xmm2, %xmm2     # u1_i * v1[j]
    vaddsd  (%r13, %rbx, 8), %xmm2, %xmm2
    movq    -88(%rbp), %r10
    vmovsd  (%r10, %rbx, 8), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3     # u2_i * v2[j]
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%r13, %rbx, 8)
    addq    $1, %rbx
    jmp     .Ls1_scal

.Ls1_next_i:
    addq    $1, %r12
    jmp     .Ls1_i

.Ls1_end:

# ======================================================================
# Step 2:  x = x + beta * A^T * y + z
# Implemented as: for each i: x[j] += (beta*y[i]) * A[i,j];  then x += z.
# ======================================================================
    movq    -48(%rbp), %rdi         # n
    movq    -56(%rbp), %r13         # A
    movq    -112(%rbp), %r12        # y
    movq    -104(%rbp), %r15        # x
    vmovsd  -136(%rbp), %xmm7       # beta
    movq    %rdi, %r14
    andq    $-4, %r14

    xorq    %rbx, %rbx              # i
.Ls2_i:
    cmpq    %rdi, %rbx
    jge     .Ls2_end

    vmovsd  (%r12, %rbx, 8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0     # coeff = beta * y[i]
    vbroadcastsd %xmm0, %ymm0

    movq    %rbx, %rax
    imulq   %rdi, %rax
    leaq    (%r13, %rax, 8), %r8    # &A[i*n]

    xorq    %rcx, %rcx              # j
.Ls2_vec:
    cmpq    %r14, %rcx
    jge     .Ls2_scal
    vmovupd (%r8, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r15, %rcx, 8), %ymm1, %ymm2
    vmovupd %ymm2, (%r15, %rcx, 8)
    addq    $4, %rcx
    jmp     .Ls2_vec

.Ls2_scal:
    cmpq    %rdi, %rcx
    jge     .Ls2_next_i
    vmovsd  (%r8, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r15, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15, %rcx, 8)
    addq    $1, %rcx
    jmp     .Ls2_scal

.Ls2_next_i:
    addq    $1, %rbx
    jmp     .Ls2_i

.Ls2_end:
    # x[j] += z[j]
    movq    -120(%rbp), %r8         # z
    xorq    %rcx, %rcx
.Ls2z_vec:
    cmpq    %r14, %rcx
    jge     .Ls2z_scal
    vmovupd (%r8, %rcx, 8), %ymm0
    vaddpd  (%r15, %rcx, 8), %ymm0, %ymm1
    vmovupd %ymm1, (%r15, %rcx, 8)
    addq    $4, %rcx
    jmp     .Ls2z_vec
.Ls2z_scal:
    cmpq    %rdi, %rcx
    jge     .Ls3_init
    vmovsd  (%r8, %rcx, 8), %xmm0
    vaddsd  (%r15, %rcx, 8), %xmm0, %xmm1
    vmovsd  %xmm1, (%r15, %rcx, 8)
    addq    $1, %rcx
    jmp     .Ls2z_scal

# ======================================================================
# Step 3:  w[i] = w[i] + alpha * sum_j A[i,j] * x[j]
# ======================================================================
.Ls3_init:
    movq    -48(%rbp), %rdi         # n
    movq    -56(%rbp), %r13         # A
    movq    -104(%rbp), %r12        # x
    movq    -96(%rbp),  %r15        # w
    vmovsd  -128(%rbp), %xmm7       # alpha
    movq    %rdi, %r14
    andq    $-8, %r14               # n & ~7

    xorq    %rbx, %rbx              # i
.Ls3_i:
    cmpq    %rdi, %rbx
    jge     .Ldone

    movq    %rbx, %rax
    imulq   %rdi, %rax
    leaq    (%r13, %rax, 8), %r8    # &A[i*n]

    vxorpd  %ymm2, %ymm2, %ymm2     # acc0 (4 lanes)
    vxorpd  %ymm3, %ymm3, %ymm3     # acc1 (4 lanes)
    vxorpd  %ymm4, %ymm4, %ymm4     # acc2 (scalar tail in lane 0)
    xorq    %rcx, %rcx              # j

.Ls3_vec:
    cmpq    %r14, %rcx
    jge     .Ls3_scal
    vmovupd (%r8, %rcx, 8), %ymm0
    vmovupd (%r12, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 32(%r8, %rcx, 8), %ymm0
    vmovupd 32(%r12, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $8, %rcx
    jmp     .Ls3_vec

.Ls3_scal:
    cmpq    %rdi, %rcx
    jge     .Ls3_reduce
    vmovsd  (%r8, %rcx, 8), %xmm0
    vmulsd  (%r12, %rcx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $1, %rcx
    jmp     .Ls3_scal

.Ls3_reduce:
    # combine acc0 + acc1 + scalar tail
    vaddpd      %ymm2, %ymm3, %ymm3          # 4-lane sum
    vextractf128 $1, %ymm3, %xmm5             # high 128
    vaddpd      %xmm5, %xmm3, %xmm3           # 2-lane
    vhaddpd     %xmm3, %xmm3, %xmm3           # lane0 = total
    vaddsd      %xmm3, %xmm4, %xmm3           # add scalar tail
    vmulsd      %xmm7, %xmm3, %xmm3           # * alpha
    vaddsd      (%r15, %rbx, 8), %xmm3, %xmm3 # + w[i]
    vmovsd      %xmm3, (%r15, %rbx, 8)

    addq    $1, %rbx
    jmp     .Ls3_i

.Ldone:
    vzeroupper
    addq    $136, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
