    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
# Arguments:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   Stack:
#   8(%rsp) = w
#   16(%rsp) = x
#   24(%rsp) = y
#   32(%rsp) = z

gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments
    movq  16(%rbp), %r10   # w    (after push rbp: rbp = rsp at entry, so 8+8=16)
    movq  24(%rbp), %r11   # x
    movq  32(%rbp), %r12   # y
    movq  40(%rbp), %r13   # z

    # 1) A += u1*v1^T + u2*v2^T
    xorl  %r14d, %r14d          # row = 0
.Lrow_loop:
    cmpq  %rdi, %r14
    jge   .Lrow_done

    movsd (%rdx,%r14,8), %xmm2   # u1[i]
    vbroadcastsd %xmm2, %ymm5    # ymm5 = [u1_i]*4
    movsd (%r8,%r14,8), %xmm3    # u2[i]
    vbroadcastsd %xmm3, %ymm6    # ymm6 = [u2_i]*4

    movq  %r14, %rax
    imulq %rdi, %rax
    leaq  (%rsi,%rax,8), %rbx    # base pointer to A[i][0]

    xorl  %r15d, %r15d           # col = 0
.Lcol_loop:
    cmpq  %rdi, %r15
    jge   .Lcol_done

    movq  %rdi, %rax
    subq  %r15, %rax
    cmpq  $4, %rax
    jl    .Lscalar

    vmovupd (%rcx,%r15,8), %ymm7
    vmovupd (%r9,%r15,8), %ymm8

    vmulpd %ymm5, %ymm7, %ymm9
    vmulpd %ymm6, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm11

    vmovupd (%rbx,%r15,8), %ymm12
    vaddpd %ymm11, %ymm12, %ymm12
    vmovupd %ymm12, (%rbx,%r15,8)

    addq  $4, %r15
    jmp   .Lcol_loop

.Lscalar:
    movsd (%rcx,%r15,8), %xmm7
    movsd (%r9,%r15,8), %xmm8

    mulsd %xmm2, %xmm7
    mulsd %xmm3, %xmm8
    addsd %xmm7, %xmm8

    movsd (%rbx,%r15,8), %xmm9
    addsd %xmm8, %xmm9
    movsd %xmm9, (%rbx,%r15,8)

    incq %r15
    jmp  .Lcol_loop

.Lcol_done:
    incq %r14
    jmp  .Lrow_loop

.Lrow_done:

    # 2) x = x + beta * A^T * y + z
    xorl  %r14d, %r14d        # j = 0
.Lx_loop:
    cmpq  %rdi, %r14
    jge   .Lx_done

    vxorpd %xmm4, %xmm4, %xmm4
    xorl  %r15d, %r15d        # i = 0
.Lx_inner:
    cmpq  %rdi, %r15
    jge   .Lx_inner_done

    movq  %r15, %rax
    imulq %rdi, %rax
    addq  %r14, %rax
    movsd (%rsi,%rax,8), %xmm5
    movsd (%r12,%r15,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4

    incq %r15
    jmp  .Lx_inner

.Lx_inner_done:
    mulsd %xmm1, %xmm4
    movsd (%r11,%r14,8), %xmm5
    addsd %xmm4, %xmm5
    movsd (%r13,%r14,8), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r11,%r14,8)

    incq %r14
    jmp  .Lx_loop

.Lx_done:

    # 3) w = w + alpha * A * x
    xorl  %r14d, %r14d        # row
.Lw_loop:
    cmpq  %rdi, %r14
    jge   .Lw_done

    vxorpd %xmm4, %xmm4, %xmm4
    movq  %r14, %rax
    imulq %rdi, %rax
    leaq  (%rsi,%rax,8), %rbx

    xorl  %r15d, %r15d
.Lw_inner:
    cmpq  %rdi, %r15
    jge   .Lw_inner_done

    movsd (%rbx,%r15,8), %xmm5
    movsd (%r11,%r15,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4

    incq %r15
    jmp  .Lw_inner

.Lw_inner_done:
    mulsd %xmm0, %xmm4
    movsd (%r10,%r14,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10,%r14,8)

    incq %r14
    jmp  .Lw_loop

.Lw_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
