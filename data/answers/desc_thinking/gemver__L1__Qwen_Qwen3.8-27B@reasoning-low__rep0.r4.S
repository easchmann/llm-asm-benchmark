.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save alpha, beta, u2 to stack
    movsd   %xmm0, (%rsp)         # alpha at rsp+0
    movsd   %xmm1, 8(%rsp)        # beta at rsp+8
    movq    %r9, 16(%rsp)         # u2 pointer at rsp+16

    # Register assignments
    movq    %rdi, %r12            # r12 = n
    movq    %rdx, %r13            # r13 = A
    movq    %rcx, %r14            # r14 = u1
    movq    %r8,  %r15            # r15 = v1

    # Load remaining pointer args from original stack frame
    # Original rsp = current rsp + 6*8 + 48 = current rsp + 96
    movq    96(%rsp),  %r10       # r10 = v2
    movq    104(%rsp), %r11       # r11 = w
    movq    112(%rsp), %rbx       # rbx = x
    movq    120(%rsp), %rcx       # rcx = y
    movq    128(%rsp), %r8        # r8  = z

    # ============================================================
    # STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    testq   %r12, %r12
    jz      .Lskip1

    movq    %r12, %r9
.Lstep1_outer:
    decq    %r9                   # r9 = i
    movq    %r9, %rax
    imulq   %r12, %rax            # rax = i * n
    leaq    (%r13, %rax, 8), %rsi # rsi = &A[i][0]

    # Broadcast u1[i] and u2[i] to YMM
    vbroadcastsd (%r14, %r9, 8), %ymm0
    movq    16(%rsp), %rax
    vbroadcastsd (%rax, %r9, 8), %ymm1

    # Vector part: 4 doubles per iteration
    movq    %r12, %rdx
    shrq    $2, %rdx              # rdx = n/4
    salq    $3, %rdx              # rdx = (n/4)*4
    movq    %rdx, %rbp
    shrq    $2, %rbp              # rbp = n/4 (iterations)
    xorq    %rdi, %rdi            # rdi = 0 (element offset)

.Lstep1_vec:
    vmovupd (%r15, %rdi, 8), %ymm2
    vmovupd (%r10, %rdi, 8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd (%rsi, %rdi, 8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm2
    vmovupd %ymm2, (%rsi, %rdi, 8)
    addq    $4, %rdi
    decq    %rbp
    jnz     .Lstep1_vec

    # Scalar remainder
    movq    %r12, %rbp
    subq    %rdx, %rbp            # rbp = n - (n/4)*4
.Lstep1_rem:
    testq   %rbp, %rbp
    jz      .Lstep1_rem_done
    leaq    (%r14, %r9, 8), %rax
    movsd   (%rax), %xmm2
    leaq    (%r15, %rdi, 8), %rax
    mulsd   (%rax), %xmm2
    movq    16(%rsp), %rax
    leaq    (%rax, %r9, 8), %rax
    movsd   (%rax), %xmm3
    leaq    (%r10, %rdi, 8), %rax
    mulsd   (%rax), %xmm3
    addsd   %xmm3, %xmm2
    leaq    (%rsi, %rdi, 8), %rax
    movsd   (%rax), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rax)
    addq    $8, %rdi
    decq    %rbp
    jnz     .Lstep1_rem
.Lstep1_rem_done:

    cmpq    $0, %r9
    jne     .Lstep1_outer
.Lskip1:

    # ============================================================
    # STEP 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ============================================================
    testq   %r12, %r12
    jz      .Lskip2

    movq    %r12, %r9
.Lstep2_outer:
    decq    %r9                   # r9 = i
    leaq    (%r13, %r9, 8), %rsi  # rsi = &A[0][i]
    movq    %r12, %rdx
    salq    $3, %rdx              # rdx = n*8 (byte stride)

    xorpd   %xmm0, %xmm0          # accumulator = 0
    movq    %rcx, %rdi            # rdi = &y[0]
    movq    %r12, %rbp            # rbp = n (iterations)

.Lstep2_inner:
    movsd   (%rsi), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    %rdx, %rsi
    addq    $8, %rdi
    decq    %rbp
    jnz     .Lstep2_inner

    mulsd   8(%rsp), %xmm0        # * beta
    leaq    (%rbx, %r9, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)         # x[i] += beta * sum

    cmpq    $0, %r9
    jne     .Lstep2_outer
.Lskip2:

    # ============================================================
    # STEP 3: x[i] += z[i]
    # ============================================================
    testq   %r12, %r12
    jz      .Lskip3

    movq    %r12, %rdx
    shrq    $2, %rdx
    salq    $3, %rdx              # rdx = (n/4)*4
    movq    %rdx, %rbp
    shrq    $2, %rbp              # iterations = n/4
    xorq    %rdi, %rdi

.Lstep3_vec:
    vmovupd (%rbx, %rdi, 8), %ymm0
    vmovupd (%r8, %rdi, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rbx, %rdi, 8)
    addq    $4, %rdi
    decq    %rbp
    jnz     .Lstep3_vec

    # Scalar remainder
    movq    %r12, %rbp
    subq    %rdx, %rbp
.Lstep3_rem:
    testq   %rbp, %rbp
    jz      .Lskip3
    leaq    (%r8, %rdi, 8), %rax
    movsd   (%rax), %xmm0
    leaq    (%rbx, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    addq    $8, %rdi
    decq    %rbp
    jnz     .Lstep3_rem
.Lskip3:

    # ============================================================
    # STEP 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    testq   %r12, %r12
    jz      .Lskip4

    movq    %r12, %r9
.Lstep4_outer:
    decq    %r9                   # r9 = i
    movq    %r9, %rax
    imulq   %r12, %rax            # rax = i * n
    leaq    (%r13, %rax, 8), %rsi # rsi = &A[i][0]

    # 4 YMM accumulators for ILP
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Vector part: 16 elements per iteration (4 groups of 4)
    movq    %r12, %rax
    shrq    $4, %rax              # rax = n/16
    movq    %rax, %rbp            # rbp = iterations
    salq    $4, %rax              # rax = (n/16)*16
    xorq    %rdi, %rdi            # rdi = 0 (element offset)

.Lstep4_vec:
    vmovupd     (%rsi, %rdi, 8), %ymm4
    vmovupd     (%rbx, %rdi, 8), %ymm5
    vmulpd      %ymm4, %ymm5, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi, %rdi, 8), %ymm4
    vmovupd  32(%rbx, %rdi, 8), %ymm5
    vmulpd    %ymm4, %ymm5, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd  64(%rsi, %rdi, 8), %ymm4
    vmovupd  64(%rbx, %rdi, 8), %ymm5
    vmulpd    %ymm4, %ymm5, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd  96(%rsi, %rdi, 8), %ymm4
    vmovupd  96(%rbx, %rdi, 8), %ymm5
    vmulpd    %ymm4, %ymm5, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $16, %rdi
    decq    %rbp
    jnz     .Lstep4_vec

    # Scalar remainder
    movq    %r12, %rbp
    subq    %rax, %rbp            # rbp = n - (n/16)*16
.Lstep4_rem:
    testq   %rbp, %rbp
    jz      .Lstep4_rem_done
    leaq    (%rsi, %rdi, 8), %rax
    movsd   (%rax), %xmm4
    leaq    (%rbx, %rdi, 8), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rdi
    decq    %rbp
    jnz     .Lstep4_rem
.Lstep4_rem_done:

    # Horizontal sum of 4 YMM accumulators
    vaddpd  %ymm1, %ymm0, %ymm0   # ymm0 = acc0 + acc1
    vaddpd  %ymm3, %ymm2, %ymm2   # ymm2 = acc2 + acc3
    vaddpd  %ymm2, %ymm0, %ymm0   # ymm0 = all 4 partial sums

    # Sum the 4 elements within ymm0
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    movsd   %xmm0, %xmm1
    psrldq  $8, %xmm1              # xmm1 = [0, s0+s2]
    addsd   %xmm1, %xmm0           # xmm0 low = total sum

    mulsd   (%rsp), %xmm0          # * alpha
    leaq    (%r11, %r9, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)          # w[i] += alpha * sum

    cmpq    $0, %r9
    jne     .Lstep4_outer
.Lskip4:

    # Epilogue
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
