    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV:  n=rdi  alpha=xmm0  beta=xmm1  A=rsi  u1=rdx  v1=rcx  u2=r8  v2=r9
#        w=[rsp+8]  x=[rsp+16]  y=[rsp+24]  z=[rsp+32]  (at entry)
#
# Register use after prologue:
#   rbx=w  r12=x  r13=y  r14=z  r15=n&(-4)  r10=outer index  r11=A row ptr
#   rax=inner index

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack args shifted by 40 bytes: w=48(%rsp) x=56 y=64 z=72
    movq    48(%rsp), %rbx        # w
    movq    56(%rsp), %r12        # x
    movq    64(%rsp), %r13        # y
    movq    72(%rsp), %r14        # z
    movq    %rdi, %r15
    andq    $-4, %r15             # n rounded down to a multiple of 4

# ----------------------------------------------------------------------
# A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
# ----------------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
    movq    %rsi, %r11            # row pointer = &A[i*n]
.L1_outer:
    cmpq    %rdi, %r10
    jge     .L1_done
    vbroadcastsd (%rdx,%r10,8), %ymm2    # u1[i] in all lanes
    vbroadcastsd (%r8,%r10,8),  %ymm3    # u2[i] in all lanes
    xorq    %rax, %rax            # j = 0
.L1_vec:
    cmpq    %r15, %rax
    jge     .L1_tail
    vmovupd (%r11,%rax,8), %ymm4         # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5          # u1[i]*v1[j]
    vaddpd  %ymm5, %ymm4, %ymm4          # A + u1*v1
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5          # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L1_vec
.L1_tail:
    cmpq    %rdi, %rax
    jge     .L1_next
    vmovsd  (%r11,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    jmp     .L1_tail
.L1_next:
    incq    %r10
    leaq    (%r11,%rdi,8), %r11          # advance row by n doubles
    jmp     .L1_outer
.L1_done:

# ----------------------------------------------------------------------
# x[i] += beta * A[j*n+i] * y[j]
# done as: for j: x[:] += (beta * A[j][:]) * y[j]
# (same per-element operation order as the C code, vectorized over i)
# ----------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm3            # beta in all lanes
    xorq    %r10, %r10            # j = 0
    movq    %rsi, %r11            # row pointer = &A[j*n]
.L2_outer:
    cmpq    %rdi, %r10
    jge     .L2_done
    vbroadcastsd (%r13,%r10,8), %ymm5    # y[j] in all lanes
    xorq    %rax, %rax            # i = 0
.L2_vec:
    cmpq    %r15, %rax
    jge     .L2_tail
    vmovupd (%r11,%rax,8), %ymm4         # A[j][i..i+3]
    vmulpd  %ymm3, %ymm4, %ymm4          # beta * A
    vmulpd  %ymm5, %ymm4, %ymm4          # (beta*A) * y[j]
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4  # x + term
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L2_vec
.L2_tail:
    cmpq    %rdi, %rax
    jge     .L2_next
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    jmp     .L2_tail
.L2_next:
    incq    %r10
    leaq    (%r11,%rdi,8), %r11
    jmp     .L2_outer
.L2_done:

# ----------------------------------------------------------------------
# x[i] += z[i]
# ----------------------------------------------------------------------
    xorq    %rax, %rax
.L3_vec:
    cmpq    %r15, %rax
    jge     .L3_tail
    vmovupd (%r12,%rax,8), %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L3_vec
.L3_tail:
    cmpq    %rdi, %rax
    jge     .L3_done
    vmovsd  (%r12,%rax,8), %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    jmp     .L3_tail
.L3_done:

# ----------------------------------------------------------------------
# w[i] += alpha * sum_j A[i*n+j] * x[j]
# ----------------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm2            # alpha in all lanes
    xorq    %r10, %r10            # i = 0
    movq    %rsi, %r11            # row pointer = &A[i*n]
.L4_outer:
    cmpq    %rdi, %r10
    jge     .L4_done
    vxorpd  %ymm3, %ymm3, %ymm3          # accumulator
    xorq    %rax, %rax            # j = 0
.L4_vec:
    cmpq    %r15, %rax
    jge     .L4_hsum
    vmovupd (%r11,%rax,8), %ymm4         # A[i][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4          # alpha * A
    vmulpd  (%r12,%rax,8), %ymm4, %ymm4  # (alpha*A) * x[j]
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .L4_vec
.L4_hsum:
    vextractf128 $1, %ymm3, %xmm4        # sum ymm3 into xmm3
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
.L4_tail:
    cmpq    %rdi, %rax
    jge     .L4_store
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  (%r12,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rax
    jmp     .L4_tail
.L4_store:
    vaddsd  (%rbx,%r10,8), %xmm3, %xmm3  # w[i] + sum
    vmovsd  %xmm3, (%rbx,%r10,8)
    incq    %r10
    leaq    (%r11,%rdi,8), %r11
    jmp     .L4_outer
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
