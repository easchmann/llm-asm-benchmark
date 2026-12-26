# gemver.S
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 calling convention:
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z  (at entry)

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # rsp is now 48 bytes lower than at entry

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # A
    movq    %rdx, %r14      # u1
    movq    %rcx, %r15      # v1
    movq    %r8,  %rbx      # u2
    movq    %r9,  %rbp      # v2

    movq    56(%rsp), %r10  # w  (entry 8(%rsp) + 48)
    movq    64(%rsp), %r11  # x  (entry 16(%rsp) + 48)
    movq    72(%rsp), %rdi  # y  (entry 24(%rsp) + 48)
    movq    80(%rsp), %rsi  # z  (entry 32(%rsp) + 48)

    # xmm0 = alpha, xmm1 = beta (kept unchanged throughout)

    # ---------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    xorq    %rax, %rax          # i = 0
L1_outer:
    cmpq    %r12, %rax
    jge     L1_end

    movsd   (%r14,%rax,8), %xmm2   # u1[i]
    movsd   (%rbx,%rax,8), %xmm3   # u2[i]

    movq    %rax, %r8
    imulq   %r12, %r8              # i*n
    leaq    (%r13,%r8,8), %r9      # row pointer A + i*n*8

    xorq    %rcx, %rcx             # j = 0
L1_inner:
    cmpq    %r12, %rcx
    jge     L1_inner_end

    movsd   (%r9,%rcx,8), %xmm4    # A[i][j]

    movsd   (%r15,%rcx,8), %xmm5   # v1[j]
    mulsd   %xmm2, %xmm5           # u1[i]*v1[j]
    addsd   %xmm5, %xmm4

    movsd   (%rbp,%rcx,8), %xmm6   # v2[j]
    mulsd   %xmm3, %xmm6           # u2[i]*v2[j]
    addsd   %xmm6, %xmm4

    movsd   %xmm4, (%r9,%rcx,8)

    incq    %rcx
    jmp     L1_inner
L1_inner_end:

    incq    %rax
    jmp     L1_outer
L1_end:

    # ---------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ---------------------------------------------------------
    xorq    %rax, %rax             # i = 0
L2_outer:
    cmpq    %r12, %rax
    jge     L2_end

    xorpd   %xmm2, %xmm2           # sum = 0

    xorq    %rcx, %rcx             # j = 0
L2_inner:
    cmpq    %r12, %rcx
    jge     L2_inner_end

    movq    %rcx, %r8
    imulq   %r12, %r8              # j*n
    addq    %rax, %r8              # j*n + i
    movsd   (%r13,%r8,8), %xmm3    # A[j][i]

    movsd   (%rdi,%rcx,8), %xmm4   # y[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     L2_inner
L2_inner_end:

    mulsd   %xmm1, %xmm2           # beta * sum

    movsd   (%r11,%rax,8), %xmm3   # x[i]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11,%rax,8)

    incq    %rax
    jmp     L2_outer
L2_end:

    # ---------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ---------------------------------------------------------
    xorq    %rax, %rax
L3_loop:
    cmpq    %r12, %rax
    jge     L3_end

    movsd   (%r11,%rax,8), %xmm2
    movsd   (%rsi,%rax,8), %xmm3   # z[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     L3_loop
L3_end:

    # ---------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ---------------------------------------------------------
    xorq    %rax, %rax             # i = 0
L4_outer:
    cmpq    %r12, %rax
    jge     L4_end

    xorpd   %xmm2, %xmm2           # sum = 0

    movq    %rax, %r8
    imulq   %r12, %r8              # i*n
    leaq    (%r13,%r8,8), %r9      # row pointer A[i]

    xorq    %rcx, %rcx             # j = 0
L4_inner:
    cmpq    %r12, %rcx
    jge     L4_inner_end

    movsd   (%r9,%rcx,8), %xmm3    # A[i][j]
    movsd   (%r11,%rcx,8), %xmm4   # x[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     L4_inner
L4_inner_end:

    mulsd   %xmm0, %xmm2           # alpha * sum

    movsd   (%r10,%rax,8), %xmm3   # w[i]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%rax,8)

    incq    %rax
    jmp     L4_outer
L4_end:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
