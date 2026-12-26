    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
#   rdi = n          xmm0 = alpha    xmm1 = beta
#   rsi = A          rdx = u1        rcx = v1
#   r8  = u2         r9  = v2
#   stack on entry: 8(%rsp)=w  16(%rsp)=x  24(%rsp)=y  32(%rsp)=z
#
# After 5 pushes: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp).
#   r10 = w, r11 = x, rbx = y, r12 = z
#   r13 = current row of A, r14 = row index, rax = column index
#   r15 = n & -4, ymm0 = alpha (bcast), ymm1 = beta (bcast)

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          # w
    movq    56(%rsp), %r11          # x
    movq    64(%rsp), %rbx          # y
    movq    72(%rsp), %r12          # z

    movq    %rdi, %r15
    andq    $-4, %r15               # n & -4

    vbroadcastsd %xmm0, %ymm0       # alpha in all lanes
    vbroadcastsd %xmm1, %ymm1       # beta in all lanes

#----------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#----------------------------------------------------------------------
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L1_row:
    cmpq    %rdi, %r14
    jae     .L1_done
    vbroadcastsd (%rdx,%r14,8), %ymm4   # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm5    # u2[i]
    xorl    %eax, %eax
.L1_vec:
    cmpq    %r15, %rax
    jae     .L1_tail
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%rcx,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6         # u1[i] * v1[j]
    vaddpd  %ymm6, %ymm3, %ymm3
    vmovupd (%r9,%rax,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7         # u2[i] * v2[j]
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_vec
.L1_tail:
    cmpq    %rdi, %rax
    jae     .L1_nextrow
    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  (%r9,%rax,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_tail
.L1_nextrow:
    leaq    (%r13,%rdi,8), %r13         # next row: += 8*n
    incq    %r14
    jmp     .L1_row
.L1_done:

#----------------------------------------------------------------------
# Step 2: x[c] += beta * sum_r A[r][c] * y[r]   (row by row: t = beta*y[r])
#----------------------------------------------------------------------
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L2_row:
    cmpq    %rdi, %r14
    jae     .L2_done
    vbroadcastsd (%rbx,%r14,8), %ymm4   # y[r]
    vmulpd  %ymm1, %ymm4, %ymm4         # t = beta * y[r]
    xorl    %eax, %eax
.L2_vec:
    cmpq    %r15, %rax
    jae     .L2_tail
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3         # t * A[r][c]
    vmovupd (%r11,%rax,8), %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L2_vec
.L2_tail:
    cmpq    %rdi, %rax
    jae     .L2_nextrow
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    incq    %rax
    jmp     .L2_tail
.L2_nextrow:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L2_row
.L2_done:

#----------------------------------------------------------------------
# Step 3: x[c] += z[c]
#----------------------------------------------------------------------
    xorl    %eax, %eax
.L3_vec:
    cmpq    %r15, %rax
    jae     .L3_tail
    vmovupd (%r11,%rax,8), %ymm3
    vaddpd  (%r12,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L3_vec
.L3_tail:
    cmpq    %rdi, %rax
    jae     .L3_done
    vmovsd  (%r11,%rax,8), %xmm3
    vaddsd  (%r12,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)
    incq    %rax
    jmp     .L3_tail
.L3_done:

#----------------------------------------------------------------------
# Step 4: w[i] += alpha * dot(A[i][:], x[:])
#----------------------------------------------------------------------
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.L4_row:
    cmpq    %rdi, %r14
    jae     .L4_done
    vxorpd  %ymm5, %ymm5, %ymm5         # vector accumulator
    xorl    %eax, %eax
.L4_vec:
    cmpq    %r15, %rax
    jae     .L4_reduce
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $4, %rax
    jmp     .L4_vec
.L4_reduce:                                 # ymm5 -> scalar in xmm5 low
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vpermilpd $1, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
.L4_tail:
    cmpq    %rdi, %rax
    jae     .L4_store
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    incq    %rax
    jmp     .L4_tail
.L4_store:
    vmulsd  %xmm0, %xmm5, %xmm5             # alpha * dot
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L4_row
.L4_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
