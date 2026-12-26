# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Args (SysV):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Computes y = alpha * A * x + beta * B * x  (tmp used as scratch for A*x, not required to keep)

    .text
    .globl gesummv
    .type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha/beta into xmm registers that survive; move to safe regs
    # We'll keep alpha in xmm8, beta in xmm9 (broadcast later per row as needed)
    movsd   %xmm0, %xmm8      # alpha
    movsd   %xmm1, %xmm9      # beta

    movq    %rdi, %r10        # n
    movq    %rsi, %r11        # A
    movq    %rdx, %r12        # B
    movq    %rcx, %r13        # tmp (unused for output but we won't write to it; we'll just compute directly to y)
    movq    %r8,  %r14        # x
    movq    %r9,  %r15        # y

    xorq    %rax, %rax        # row index i

.Lrow_loop:
    cmpq    %r10, %rax
    jge     .Ldone

    # pointers to row i of A and B
    movq    %rax, %rbx
    imulq   %r10, %rbx         # i*n
    leaq    (%r11,%rbx,8), %rbp   # A + i*n  (row pointer for A)
    leaq    (%r12,%rbx,8), %r8    # row pointer for B  (reuse r8, x ptr is r14 now)

    xorq    %rcx, %rcx         # j = 0

    # accumulators for sum_A (A row dot x) and sum_B (B row dot x)
    vxorpd  %xmm2, %xmm2, %xmm2   # sum_A (scalar accumulate at end)
    vxorpd  %xmm3, %xmm3, %xmm3   # sum_B

    vxorpd  %ymm4, %ymm4, %ymm4   # vector accum A
    vxorpd  %ymm5, %ymm5, %ymm5   # vector accum B

    movq    %r10, %rdx
    andq    $-4, %rdx          # n rounded down to multiple of 4

.Lcol_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol_vec_done

    vmovupd (%rbp,%rcx,8), %ymm0      # A[i][j..j+3]
    vmovupd (%r8,%rcx,8), %ymm1       # B[i][j..j+3]
    vmovupd (%r14,%rcx,8), %ymm6      # x[j..j+3]

    vmulpd  %ymm0, %ymm6, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    vmulpd  %ymm1, %ymm6, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5

    addq    $4, %rcx
    jmp     .Lcol_vec

.Lcol_vec_done:
    # horizontal sum of ymm4 into xmm2, ymm5 into xmm3
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lcol_scalar:
    cmpq    %r10, %rcx
    jge     .Lrow_done

    movsd   (%rbp,%rcx,8), %xmm6
    movsd   (%r14,%rcx,8), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%r8,%rcx,8), %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm3

    incq    %rcx
    jmp     .Lcol_scalar

.Lrow_done:
    # y[i] = alpha*sum_A + beta*sum_B
    movsd   %xmm2, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rax,8)

    # also store sum_A into tmp[i] (optional, matches spec that tmp may hold A*x)
    movsd   %xmm2, (%r13,%rax,8)

    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    ret

    .size gesummv, .-gesummv
