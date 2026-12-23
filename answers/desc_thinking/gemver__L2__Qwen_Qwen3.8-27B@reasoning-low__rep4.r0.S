

```asm
.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=u1, r9=v1
# stack: u2, v2, w, x, y, z
#
# Computes in order:
#   A = A + u1*v1^T + u2*v2^T
#   x = x + beta * A^T * y + z
#   w = w + alpha * A * x

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $128, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters to local stack slots
    # [rbp+8]=ret, [rbp+16]=u2, [rbp+24]=v2, [rbp+32]=w, [rbp+40]=x, [rbp+48]=y, [rbp+56]=z
    movq    %rdi, -8(%rbp)
    movq    %rcx, -16(%rbp)
    movq    %r8,  -24(%rbp)
    movq    %r9,  -32(%rbp)
    movq    16(%rbp), -40(%rbp)
    movq    24(%rbp), -48(%rbp)
    movq    32(%rbp), -56(%rbp)
    movq    40(%rbp), -64(%rbp)
    movq    48(%rbp), -72(%rbp)
    movq    56(%rbp), -80(%rbp)
    movsd   %rsi, -88(%rbp)
    movsd   %rdx, -96(%rbp)

    movq    -8(%rbp), %rbx              # rbx = n

    # ================================================================
    # STEP 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Vectorized over columns (4 doubles per iteration)
    # ================================================================
    movq    -16(%rbp), %r12             # r12 = A
    movq    -24(%rbp), %r8              # r8  = u1
    movq    -32(%rbp), %r9              # r9  = v1
    movq    -40(%rbp), %r10             # r10 = u2
    movq    -48(%rbp), %r11             # r11 = v2

    xorq    %rax, %rax                  # i = 0
.Ls1_outer:
    cmpq    %rbx, %rax
    je      .Ls1_done
    # r13 = &A[i*n]
    movq    %rax, %r13
    imulq   %rbx, %r13
    leaq    (%r12, %r13, 8), %r13
    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%r8, %rax, 8), %ymm0
    vbroadcastsd (%r10, %rax, 8), %ymm1
    # Set up pointers for inner loop
    movq    %r9, %rsi                   # v1 ptr
    movq    %r11, %rdi                  # v2 ptr
    movq    %r13, %rdx                  # A row ptr
    movq    %rbx, %rcx
    shrq    $2, %rcx                    # n/4
.Ls1_vec:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    addpd   %ymm3, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    decq    %rcx
    jne     .Ls1_vec
    # Scalar remainder
    movq    %rbx, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Ls1_next
    movsd   (%r8, %rax, 8), %xmm6
    movsd   (%r10, %rax, 8), %xmm7
.Ls1_rem:
    movsd   (%rsi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm6, %xmm2
    mulsd   %xmm7, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm3, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    decq    %rcx
    jne     .Ls1_rem
.Ls1_next:
    incq    %rax
    jmp     .Ls1_outer
.Ls1_done:

    # ================================================================
    # STEP 2: x = x + beta * A^T * y + z
    # Phase a: x += z
    # Phase b: x += beta * A^T * y  (rank-1: for each j, x += (beta*y[j])*A[j,:])
    # ================================================================
    movq    -64(%rbp), %r8              # r8  = x
    movq    -72(%rbp), %r9              # r9  = y
    movq    -80(%rbp), %r10             # r10 = z
    movq    -16(%rbp), %r12             # r12 = A
    movsd   -96(%rbp), %xmm6            # xmm6 = beta

    # Phase a: x += z (element-wise)
    movq    %r8, %rsi
    movq    %r10, %rdi
    movq    %rbx, %rcx
    shrq    $2, %rcx
.Ls2a_vec:
    vmovupd (%rdi), %ymm0
    addpd   %ymm0, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Ls2a_vec
    movq    %rbx, %rcx
    andq    $3, %rcx
.Ls2a_rem:
    movsd   (%rdi), %xmm0
    addsd   %xmm0, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jne     .Ls2a_rem

    # Phase b: for j=0..n-1: x += (beta * y[j]) * A[j, :]
    xorq    %rax, %rax                  # j = 0
.Ls2b_outer:
    cmpq    %rbx, %rax
    je      .Ls2b_done
    # Compute (beta * y[j]) and broadcast
    movsd   (%r9, %rax, 8), %xmm0
    mulsd   %xmm6, %xmm0
    vbroadcastsd %xmm0, %ymm0
    # Row pointer: &A[j*n]
    movq    %rax, %r13
    imulq   %rbx, %r13
    leaq    (%r12, %r13, 8), %r13
    # x += (beta*y[j]) * A[j, :]
    movq    %r8, %rsi                   # x ptr
    movq    %r13, %rdi                  # A row ptr
    movq    %rbx, %rcx
    shrq    $2, %rcx
.Ls2b_vec:
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    addpd   %ymm1, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Ls2b_vec
    movq    %rbx, %rcx
    andq    $3, %rcx
.Ls2b_rem:
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jne     .Ls2b_rem
    incq    %rax
    jmp     .Ls2b_outer
.Ls2b_done:

    # ================================================================
    # STEP 3: w[i] = w[i] + alpha * (A[i,:] . x)
    # Vectorized dot product with 4-way unrolling (16 doubles per iter)
    # ================================================================
    movq    -56(%rbp), %r8              # r8  = w
    movq    -64(%rbp), %r9
