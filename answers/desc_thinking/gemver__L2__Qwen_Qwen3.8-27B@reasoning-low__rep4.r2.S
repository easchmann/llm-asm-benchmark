.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V calling convention (x86-64):
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = u1
#   rcx  = v1
#   r8   = u2
#   r9   = v2
#   [rsp+0]  = w    (7th integer arg)
#   [rsp+8]  = x    (8th integer arg)
#   [rsp+16] = y    (9th integer arg)
#   [rsp+24] = z    (10th integer arg)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $144, %rsp

    # Save callee-saved registers
    movq    %rbx, -104(%rbp)
    movq    %r12, -112(%rbp)
    movq    %r13, -120(%rbp)
    movq    %r14, -128(%rbp)
    movq    %r15, -136(%rbp)

    # Save parameters to local slots
    # After pushq %rbp; movq %rsp,%rbp, stack args are at:
    #   [rbp+16]=w, [rbp+24]=x, [rbp+32]=y, [rbp+40]=z
    movq    %rdi, -8(%rbp)       # n
    movsd   %xmm0, -88(%rbp)     # alpha
    movsd   %xmm1, -96(%rbp)     # beta
    movq    %rsi, -16(%rbp)      # A
    movq    %rdx, -24(%rbp)      # u1
    movq    %rcx, -32(%rbp)      # v1
    movq    %r8,  -40(%rbp)      # u2
    movq    %r9,  -48(%rbp)      # v2
    movq    16(%rbp), %r11
    movq    %r11, -56(%rbp)      # w
    movq    24(%rbp), %r11
    movq    %r11, -64(%rbp)      # x
    movq    32(%rbp), %r11
    movq    %r11, -72(%rbp)      # y
    movq    40(%rbp), %r11
    movq    %r11, -80(%rbp)      # z

    movq    -8(%rbp), %rbx       # rbx = n

    # ================================================================
    # STEP 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    movq    -16(%rbp), %r12      # r12 = A
    movq    -24(%rbp), %r13      # r13 = u1
    movq    -32(%rbp), %r14      # r14 = v1
    movq    -40(%rbp), %r15      # r15 = u2
    movq    -48(%rbp), %rdi      # rdi = v2

    xorq    %rax, %rax           # i = 0
.Ls1_outer:
    cmpq    %rbx, %rax
    je      .Ls1_done

    # Row pointer: &A[i*n]
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rsi

    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%r13, %rax, 8), %ymm0
    vbroadcastsd (%r15, %rax, 8), %ymm1

    # Inner loop over columns, 4 at a time
    movq    %r14, %r8
    movq    %rbx, %rcx
    shrq    $2, %rcx             # n/4

.Ls1_vec:
    vmovupd (%r8), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rsi), %ymm3, %ymm4
    vmovupd %ymm4, (%rsi)
    addq    $32, %r8
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jne     .Ls1_vec

    # Scalar remainder (n % 4 elements)
    movq    %rbx, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Ls1_next
    vmovsd  (%r13, %rax, 8), %xmm5
    vmovsd  (%r15, %rax, 8), %xmm6
.Ls1_rem:
    vmovsd  (%r8), %xmm2
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rsi), %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %r8
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jne     .Ls1_rem
.Ls1_next:
    incq    %rax
    jmp     .Ls1_outer
.Ls1_done:

    # ================================================================
    # STEP 2: x = x + beta * A^T * y + z
    # Phase a: x += z
    # Phase b: for j=0..n-1: x += beta * y[j] * A[j, :]
    # ================================================================
    movq    -64(%rbp), %r13      # r13 = x
    movq    -80(%rbp), %r14      # r14 = z

    # Phase a: x += z
    movq    %r13, %r8
    movq    %r14, %rdi
    movq    %rbx, %rcx
    shrq    $2, %rcx

.Ls2a_vec:
    vmovupd (%rdi), %ymm0
    vaddpd  (%r8), %ymm0, %ymm1
    vmovupd %ymm1, (%r8)
    addq    $32, %r8
    addq    $32, %rdi
    decq    %rcx
    jne     .Ls2a_vec

    movq    %rbx, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Ls2a_done
.Ls2a_rem:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%r8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jne     .Ls2a_rem
.Ls2a_done:

    # Phase b: x += beta * A^T * y
    # (A^T * y)[i] = sum_j A[j][i] * y[j]
    # For each j: x += beta * y[j] * A[j, :]
    movq    -72(%rbp), %r14      # r14 = y
    vmovsd  -96(%rbp), %xmm5     # xmm5 = beta
    movq    -64(%rbp), %r13      # r13 = x
    movq    -16(%rbp), %r12      # r12 = A

    xorq    %rax, %rax           # j = 0
.Ls2b_outer:
    cmpq    %rbx, %rax
    je      .Ls2b_done

    # c = beta * y[j], broadcast to ymm
    vmovsd  (%r14, %rax, 8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Row pointer: &A[j*n]
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rsi

    # x += c * A[j, :]
    movq    %r13, %r8
    movq    %rbx, %rcx
    shrq    $2, %rcx

.Ls2b_vec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8), %ymm1, %ymm2
    vmovupd %ymm2, (%r8)
    addq    $32, %r8
    addq    $32, %rsi
    decq    %rcx
    jne     .Ls2b_vec

    movq    %rbx, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Ls2b_next
.Ls2b_rem:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%r8)
    addq    $8, %r8
    addq    $8, %rsi
    decq    %rcx
    jne     .Ls2b_rem
.Ls2b_next:
    incq    %rax
    jmp     .Ls2b_outer
.Ls2b_done:

    # ================================================================
    # STEP 3: w[i] = w[i] + alpha * (A[i,:] . x)
    # Dot product using 4 ymm accumulators, 16 elements per iteration
    # ================================================================
    movq    -56(%rbp), %r13      # r13 = w
    movq    -64(%rbp), %r14      # r14 = x
    vmovsd  -88(%rbp), %xmm5     # xmm5 = alpha
    movq    -16(%rbp), %r12      # r12 = A

    xorq    %rax, %rax           # i = 0
.Ls3_outer:
    cmpq    %rbx, %rax
    je      .Ls3_done

    # Row pointer: &A[i*n]
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12, %rcx, 8), %rsi

    # Initialize accumulators
    movq    %r14, %r8
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main loop: 16 elements per iteration
    movq    %rbx, %rcx
    shrq    $4, %rcx             # n/16

.Ls3_vec:
    vmovupd (%rsi), %ymm4
    vmovupd (%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%r8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %r8
    decq    %rcx
    jne     .Ls3_vec

    # Scalar remainder: n % 16 elements
    movq    %rbx, %rcx
    andq    $15, %rcx
    testq   %rcx, %rcx
    je      .Ls3_reduce
.Ls3_rem:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%r8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rcx
    jne     .Ls3_rem

.Ls3_reduce:
    # Reduce 4 ymm accumulators to scalar
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Horizontal sum of ymm0 (4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # w[i] += alpha * dot_product
    movq    %rax, %rcx
    leaq    (%r13, %rcx, 8), %r9
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r9), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

    incq    %rax
    jmp     .Ls3_outer
.Ls3_done:

    # Epilogue
    movq    -104(%rbp), %rbx
    movq    -112(%rbp), %r12
    movq    -120(%rbp), %r13
    movq    -128(%rbp), %r14
    movq    -136(%rbp), %r15
    leave
    ret

.size gemver, .-gemver
