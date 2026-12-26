.text
.align 16
.globl gemver
.type gemver, @function

gemver:
    # System V AMD64 ABI register mapping:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # Stack: [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z
    # Callee-saved: rbx, rbp, r12, r13, r14, r15

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save stack arguments to callee-saved registers
    movq    16(%rbp), %r13   # w
    movq    24(%rbp), %r14   # x
    movq    32(%rbp), %r15   # y
    movq    40(%rbp), %rbx   # z

    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r11       # r11 = A (base, preserved)
    movq    %rdx, %rsi       # rsi = u1
    movq    %rcx, %r8        # r8  = v1
    movq    %r9, %r10        # r10 = v2
    movq    %r8, %r9         # r9  = u2 (r8 was v1, now free)
    # Now: rsi=u1, r8=v1, r9=u2, r10=v2, r11=A_base, r12=n
    # r13=w, r14=x, r15=y, rbx=z

    vmovsd  %xmm0, -8(%rbp)   # spill alpha
    vmovsd  %xmm1, -16(%rbp)  # spill beta

    testq   %r12, %r12
    jle     .Lexit

    # ------------------------------------------------------------
    # Kernel 1: A += u1*v1^T + u2*v2^T
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Outer loop i, inner loop j vectorized by 4 (AVX2).
    # ------------------------------------------------------------
    xorq    %rax, %rax       # i = 0
    movq    %r11, %rdi       # rdi = current row pointer (A + i*n*8)

.Louter1:
    # Load u1[i], u2[i] and broadcast to YMM
    vmovsd  (%rsi,%rax,8), %xmm2      # u1[i]
    vmovsd  (%r9,%rax,8), %xmm3       # u2[i]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = [u1[i]] x4
    vbroadcastsd %xmm3, %ymm3         # ymm3 = [u2[i]] x4

    xorq    %rdx, %rdx       # j = 0
.Linner1:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r8,%rdx,8), %ymm0       # v1[j..j+3]
    vmovupd (%r10,%rdx,8), %ymm1      # v2[j..j+3]

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm0, %ymm2, %ymm0       # ymm0 = u1[i]*v1
    vmulpd  %ymm1, %ymm3, %ymm1       # ymm1 = u2[i]*v2
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 = update vector

    # Load A[i*n + j], add, store
    vmovupd (%rdi,%rdx,8), %ymm1      # A[i*n + j]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rdx,8)

    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .Linner1

    # Next row
    leaq    (%rdi,%r12,8), %rdi       # rdi += n*8
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter1

    # ------------------------------------------------------------
    # Kernel 2: x += beta * A^T * y
    # x[i] += beta * sum_j A[j*n + i] * y[j]
    # Vectorize over i (columns) for each row j.
    # For fixed j: y[j] scalar, row j of A contiguous.
    # x[i] += beta * y[j] * A[j*n + i]
    # ------------------------------------------------------------
    vmovsd  -16(%rbp), %xmm4   # beta
    vbroadcastsd %xmm4, %ymm4  # ymm4 = beta

    xorq    %rax, %rax       # j = 0
    movq    %r11, %rdi       # rdi = row pointer (A + j*n*8)

.Louter2:
    # Load y[j] and compute beta * y[j]
    vmovsd  (%r15,%rax,8), %xmm0    # y[j]
    vbroadcastsd %xmm0, %ymm0       # ymm0 = y[j]
    vmulpd  %ymm4, %ymm0, %ymm0     # ymm0 = beta * y[j]

    xorq    %rdx, %rdx       # i = 0
.Linner2:
    # Load A[j*n + i .. i+3]
    vmovupd (%rdi,%rdx,8), %ymm1
    # Multiply by beta*y[j]
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load x[i..i+3], add, store
    vmovupd (%r14,%rdx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rdx,8)

    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .Linner2

    # Next row j
    leaq    (%rdi,%r12,8), %rdi       # rdi += n*8
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter2

    # ------------------------------------------------------------
    # Kernel 3: x += z
    # ------------------------------------------------------------
    xorq    %rax, %rax
.Lkernel3:
    vmovupd (%rbx,%rax,8), %ymm0      # z
    vmovupd (%r14,%rax,8), %ymm1      # x
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lkernel3

    # ------------------------------------------------------------
    # Kernel 4: w += alpha * A * x
    # w[i] += alpha * sum_j A[i*n + j] * x[j]
    # Outer loop i, inner loop j vectorized.
    # Accumulate dot product in YMM, horizontal sum at end.
    # ------------------------------------------------------------
    vmovsd  -8(%rbp), %xmm4   # alpha
    vbroadcastsd %xmm4, %ymm4 # ymm4 = alpha (for vmulsd later use xmm4)

    xorq    %rax, %rax       # i = 0
    movq    %r11, %rdi       # rdi = row pointer (A + i*n*8)

.Louter4:
    vxorpd  %ymm5, %ymm5, %ymm5   # accumulator = 0

    xorq    %rdx, %rdx       # j = 0
.Linner4:
    vmovupd (%rdi,%rdx,8), %ymm0      # A[i][j..j+3]
    vmovupd (%r14,%rdx,8), %ymm1      # x[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0       # A * x
    vaddpd  %ymm0, %ymm5, %ymm5       # acc +=
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .Linner4

    # Horizontal sum of ymm5 (4 doubles)
    vextractf128 $1, %ymm5, %xmm6     # high 128 bits
    vaddpd  %xmm6, %xmm5, %xmm5       # add low + high -> 2 doubles
    vhaddpd %xmm5, %xmm5, %xmm5       # hadd -> [sum0+sum1, sum2+sum3]
    vhaddpd %xmm5, %xmm5, %xmm5       # hadd -> [total, total]
    # xmm5[0] = dot product

    vmulsd  %xmm4, %xmm5, %xmm5       # * alpha

    # Load w[i], add, store
    vmovsd  (%r13,%rax,8), %xmm0      # w[i]
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)

    # Next row
    leaq    (%rdi,%r12,8), %rdi       # rdi += n*8
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter4

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
