.text
.globl gemver
.type gemver, @function

# System V AMD64 ABI argument mapping:
#   %rdi = n, %rsi = A, %rdx = u1, %rcx = v1
#   %r8 = u2, %r9 = v2
#   [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
#   %xmm0 = alpha, %xmm1 = beta

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments to local slots
    movq    %rdi, -8(%rbp)           # n
    vmovsd  %xmm0, -16(%rbp)         # alpha
    vmovsd  %xmm1, -24(%rbp)         # beta
    movq    %rsi, %r12               # A
    movq    %rdx, %r13               # u1
    movq    %rcx, %r14               # v1
    movq    %r8,  %r15               # u2
    movq    %r9,  -32(%rbp)         # v2
    movq    16(%rbp), -40(%rbp)     # w
    movq    24(%rbp), -48(%rbp)     # x
    movq    32(%rbp), -56(%rbp)     # y
    movq    40(%rbp), -64(%rbp)     # z

    movq    -8(%rbp), %rax
    testq   %rax, %rax
    jz      .Ldone

    ############################################################
    # LOOP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Vectorized over j (4 doubles per iteration with AVX)
    ############################################################
    movq    -8(%rbp), %rsi           # n
    movq    $0, %rax                 # i = 0

.L1_outer:
    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%r13, %rax, 8), %ymm0
    vbroadcastsd (%r15, %rax, 8), %ymm1
    vmovsd    (%r13, %rax, 8), %xmm5
    vmovsd    (%r15, %rax, 8), %xmm6

    # Row pointer: &A[i*n]
    movq    -8(%rbp), %rdx
    imulq   %rax, %rdx
    leaq    (%r12, %rdx, 8), %r8

    # Vectorized inner loop over j
    movq    $0, %rcx
    movq    -8(%rbp), %rdx
    leaq    (%rdx, 8), %r9
    andq    $248, %r9               # (n & ~3) * 8 bytes

.L1_vec:
    cmpq    %rcx, %r9
    jge     .L1_vec_done
    vmovupd (%r14, %rcx), %ymm2      # v1[j..j+3]
    movq    -32(%rbp), %r11
    vmovupd (%r11, %rcx), %ymm3      # v2[j..j+3]
    vmovupd (%r8, %rcx), %ymm4       # A[i*n+j..i*n+j+3]
    vmulpd  %ymm0, %ymm2, %ymm2      # v1 * u1[i]
    vmulpd  %ymm1, %ymm3, %ymm3      # v2 * u2[i]
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rcx)
    addq    $32, %rcx
    jmp     .L1_vec

.L1_vec_done:
    shrq    $3, %rcx                 # element index for scalar tail
.L1_scalar:
    movq    -8(%rbp), %rdx
    cmpq    %rcx, %rdx
    jge     .L1_next_i
    vmovsd  (%r14, %rcx, 8), %xmm7
    vmulpd  %xmm5, %xmm7, %xmm7
    movq    -32(%rbp), %r11
    vmovsd  (%r11, %rcx, 8), %xmm8
    vmulpd  %xmm6, %xmm8, %xmm8
    vaddpd  %xmm7, %xmm8, %xmm8
    vaddsd  (%r8, %rcx, 8), %xmm8, %xmm8
    vmovsd  %xmm8, (%r8, %rcx, 8)
    incq    %rcx
    jmp     .L1_scalar

.L1_next_i:
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L1_outer

    ############################################################
    # LOOP 2: x[i] += beta * A[j*n+i] * y[j]
    # Rewritten: for j: for i: x[i] += (beta*y[j]) * A[j*n+i]
    # Vectorized over i
    ############################################################
    movq    $0, %rax                 # j = 0

.L2_outer:
    # Compute beta * y[j] and broadcast
    movq    -56(%rbp), %rdx
    vmovsd  (%rdx, %rax, 8), %xmm5
    vmulpd  -24(%rbp), %xmm5, %xmm5  # beta * y[j]
    vbroadcastsd %xmm5, %ymm0

    # Row pointer: &A[j*n]
    movq    -8(%rbp), %rdx
    imulq   %rax, %rdx
    leaq    (%r12, %rdx, 8), %r8

    movq    -48(%rbp), %r9           # x

    # Vectorized inner loop over i
    movq    $0, %rcx
    movq    -8(%rbp), %rdx
    leaq    (%rdx, 8), %r10
    andq    $248, %r10

.L2_vec:
    cmpq    %rcx, %r10
    jge     .L2_vec_done
    vmovupd (%r8, %rcx), %ymm1       # A[j*n + i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1      # (beta*y[j]) * A[j*n+i..]
    vmovupd (%r9, %rcx), %ymm2       # x[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %rcx)
    addq    $32, %rcx
    jmp     .L2_vec

.L2_vec_done:
    shrq    $3, %rcx
.L2_scalar:
    movq    -8(%rbp), %rdx
    cmpq    %rcx, %rdx
    jge     .L2_next_j
    vmovsd  (%r8, %rcx, 8), %xmm7
    vmulpd  %xmm5, %xmm7, %xmm7
    vmovsd  (%r9, %rcx, 8), %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  %xmm8, (%r9, %rcx, 8)
    incq    %rcx
    jmp     .L2_scalar

.L2_next_j:
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L2_outer

    ############################################################
    # LOOP 3: x[i] += z[i]
    ############################################################
    movq    -48(%rbp), %r9           # x
    movq    -64(%rbp), %r10          # z
    movq    $0, %rdx
    movq    -8(%rbp), %rax
    leaq    (%rax, 8), %rcx
    andq    $248, %rcx

.L3_vec:
    cmpq    %rdx, %rcx
    jge     .L3_vec_done
    vmovupd (%r9, %rdx), %ymm0
    vmovupd (%r10, %rdx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rdx)
    addq    $32, %rdx
    jmp     .L3_vec

.L3_vec_done:
    shrq    $3, %rdx
.L3_scalar:
    movq    -8(%rbp), %rax
    cmpq    %rdx, %rax
    jge     .L3_done
    vmovsd  (%r10, %rdx, 8), %xmm0
    vmovsd  (%r9, %rdx, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9, %rdx, 8)
    incq    %rdx
    jmp     .L3_scalar

.L3_done:

    ############################################################
    # LOOP 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
    # Vectorized over j, horizontal sum at end of each row
    ############################################################
    movq    -48(%rbp), %r9           # x
    movq    -40(%rbp), %r10          # w
    movq    $0, %rax                 # i = 0

.L4_outer:
    # Row pointer: &A[i*n]
    movq    -8(%rbp), %rdx
    imulq   %rax, %rdx
    leaq    (%r12, %rdx, 8), %r8

    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized inner loop over j
    movq    $0, %rcx
    movq    -8(%rbp), %rdx
    leaq    (%rdx, 8), %r11
    andq    $248, %r11

.L4_vec:
    cmpq    %rcx, %r11
    jge     .L4_vec_done
    vmovupd (%r8, %rcx), %ymm1       # A[i*n + j..j+3]
    vmovupd (%r9, %rcx), %ymm2       # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1      # A * x
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate
    addq    $32, %rcx
    jmp     .L4_vec

.L4_vec_done:
    # Horizontal sum: ymm0 = [d0,d1,d2,d3] -> scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vpaddsd  %xmm1, %xmm0, %xmm0     # [d0+d2, d1+d3]
    movhlps  %xmm0, %xmm1            # [d1+d3, d1+d3]
    vpaddsd  %xmm1, %xmm0, %xmm0     # [sum, sum]

    # Scalar remainder
    shrq    $3, %rcx
.L4_scalar:
    movq    -8(%rbp), %rdx
    cmpq    %rcx, %rdx
    jge     .L4_finish
    vmovsd  (%r8, %rcx, 8), %xmm1
    vmulsd  (%r9, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .L4_scalar

.L4_finish:
    # w[i] += alpha * dot
    vmulsd  -16(%rbp), %xmm0, %xmm0
    vmovsd  (%r10, %rax, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %rax, 8)

    incq    %rax
    movq    -8(%rbp), %rdx
    cmpq    %rax, %rdx
    jl      .L4_outer

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size gemver, .-gemver
