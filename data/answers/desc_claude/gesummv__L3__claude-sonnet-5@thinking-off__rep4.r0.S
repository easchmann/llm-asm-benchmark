# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# For each row i:
#   s = sum_j A[i*n+j] * x[j]
#   t = sum_j B[i*n+j] * x[j]
#   y[i] = alpha*s + beta*t
# (tmp is scratch, we don't bother writing to it)

.globl gesummv
.type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha, beta in xmm registers that survive (we don't call anything)
    # xmm0 = alpha, xmm1 = beta -- keep as is, no calls made.

    movq    %rdi, %r10        # n -> r10 (loop bound, row count)
    xorq    %r11, %r11        # r11 = i (row index)

.Lrow_loop:
    cmpq    %r10, %r11
    jge     .Ldone

    # compute base pointers for row i
    movq    %r11, %rax
    imulq   %r10, %rax        # rax = i*n
    leaq    (%rsi,%rax,8), %r12   # r12 = &A[i*n]  (row pointer into A)
    leaq    (%rdx,%rax,8), %r13   # r13 = &B[i*n]  (row pointer into B)

    xorq    %rcx, %rcx        # j = 0 (reuse rcx as loop counter; tmp ptr not needed)

    # accumulators
    vxorpd  %xmm2, %xmm2, %xmm2    # sum for A (scalar accumulation via xmm2 low)
    vxorpd  %xmm3, %xmm3, %xmm3    # sum for B

    # vector accumulators for AVX part
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    movq    %r10, %r14        # n
    movq    %r14, %r15
    andq    $-4, %r15         # r15 = n rounded down to multiple of 4

.Lcol_vec_loop:
    cmpq    %r15, %rcx
    jge     .Lcol_vec_done

    vmovupd (%r12,%rcx,8), %ymm6      # A row chunk
    vmovupd (%r13,%rcx,8), %ymm7      # B row chunk
    vmovupd (%r8,%rcx,8), %ymm8       # x chunk

    vmulpd  %ymm6, %ymm8, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %rcx
    jmp     .Lcol_vec_loop

.Lcol_vec_done:
    # horizontal sum of ymm4 into xmm2, ymm5 into xmm3
    vextractf128 $1, %ymm4, %xmm9
    vaddpd  %xmm9, %xmm4, %xmm4       # xmm4 = low128 + high128
    vhaddpd %xmm4, %xmm4, %xmm4       # sum both doubles into xmm4[0]
    vaddsd  %xmm4, %xmm2, %xmm2       # add to accumulator xmm2

    vextractf128 $1, %ymm5, %xmm9
    vaddpd  %xmm9, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lcol_scalar_loop:
    cmpq    %r14, %rcx
    jge     .Lcol_scalar_done

    vmovsd  (%r12,%rcx,8), %xmm6
    vmovsd  (%r13,%rcx,8), %xmm7
    vmovsd  (%r8,%rcx,8), %xmm8

    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    incq    %rcx
    jmp     .Lcol_scalar_loop

.Lcol_scalar_done:
    # y[i] = alpha*xmm2 + beta*xmm3
    vmulsd  %xmm0, %xmm2, %xmm6   # alpha * s
    vmulsd  %xmm1, %xmm3, %xmm7   # beta * t
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r9,%r11,8)

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size gesummv, .-gesummv
