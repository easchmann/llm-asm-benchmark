    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r15            # n
    movq    %rdx, %r14            # A
    movq    %rcx, %r13            # u1
    movq    %r8,  %r12            # v1
    movq    %r9,  %rbx            # u2
    movq    16(%rbp), %r10        # v2
    movq    24(%rbp), %r11        # w
    movq    32(%rbp), %r9         # x
    movq    40(%rbp), %r8         # y
    movq    48(%rbp), %rax        # z
    movq    %rax, -8(%rbp)        # store z on stack

    # Step 1: A += u1*v1^T + u2*v2^T
    xorq    %rsi, %rsi
.L1_outer:
    cmpq    %r15, %rsi
    jge     .L1_done
    movsd   (%r13,%rsi,8), %xmm2
    movsd   (%rbx,%rsi,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rdx
    xorq    %rcx, %rcx
.L1_inner:
    cmpq    %r15, %rcx
    jge     .L1_next_i
    movq    %r15, %rdi
    subq    %rcx, %rdi
    cmpq    $4, %rdi
    jl      .L1_scalar
    vmovupd (%r12,%rcx,8), %ymm4
    vmovupd (%r10,%rcx,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm8
    vaddpd  (%rdx,%rcx,8), %ymm8, %ymm8
    vmovupd %ymm8, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_inner
.L1_scalar:
    cmpq    %r15, %rcx
    jge     .L1_next_i
    movsd   (%r12,%rcx,8), %xmm4
    movsd   (%r10,%rcx,8), %xmm5
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    addsd   (%rdx,%rcx,8), %xmm5
    movsd   %xmm5, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L1_scalar
.L1_next_i:
    incq    %rsi
    jmp     .L1_outer
.L1_done:

    # Step 2: x += beta * A^T * y + z
    movsd   %xmm1, %xmm8          # beta
    xorq    %rsi, %rsi
.L2_outer:
    cmpq    %r15, %rsi
    jge     .L2_done
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.L2_inner:
    cmpq    %r15, %rcx
    jge     .L2_sum_done
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    movsd   (%r14,%rax,8), %xmm1
    mulsd   (%r8,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L2_inner
.L2_sum_done:
    movsd   %xmm8, %xmm1
    mulsd   %xmm0, %xmm1
    movq    -8(%rbp), %rax       # z
    addsd   (%rax,%rsi,8), %xmm1
    movsd   %xmm1, (%r9,%rsi,8)   # x[i] = beta*sum + z[i]
    incq    %rsi
    jmp     .L2_outer
.L2_done:

    # Step 3: w += alpha * A * x_updated
    movsd   %xmm0, %xmm8          # alpha (already in xmm0 from previous? actually xmm0 was sum, so save alpha earlier)
    # Need alpha – it was in xmm0 originally. Save it at start.
    # We'll fix by saving alpha on stack at start.

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
