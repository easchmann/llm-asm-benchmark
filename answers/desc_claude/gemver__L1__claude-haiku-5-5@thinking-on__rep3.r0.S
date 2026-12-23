# gemver.S - x86-64 System V implementation of PolyBench-style gemver
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use:
#   rdi = n            xmm0 = alpha        xmm1 = beta
#   rsi = A            rdx = u1            rcx = v1
#   r8  = u2           r9  = v2
#   r10 = w            r11 = x             rax = y
#   rbx = z            rbp = row stride (n*8 bytes)
#   r12 = outer index  r13 = row pointer   r14 = inner index
#   r15 = temporary

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack arguments (6 pushes = 48 bytes above the return address)
    movq 56(%rsp), %r10     # w
    movq 64(%rsp), %r11     # x
    movq 72(%rsp), %rax     # y
    movq 80(%rsp), %rbx     # z

    leaq (,%rdi,8), %rbp    # row stride in bytes

    # ------------------------------------------------------------------
    # Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    xorl %r12d, %r12d
    movq %rsi, %r13
.Lp1_i:
    cmpq %rdi, %r12
    jge .Lp1_done

    movsd (%rdx,%r12,8), %xmm2
    unpcklpd %xmm2, %xmm2   # {u1[i], u1[i]}
    movsd (%r8,%r12,8), %xmm3
    unpcklpd %xmm3, %xmm3   # {u2[i], u2[i]}

    xorl %r14d, %r14d
.Lp1_jpair:
    leaq 2(%r14), %r15
    cmpq %rdi, %r15
    ja .Lp1_jtail
    movupd (%rcx,%r14,8), %xmm4     # v1[j], v1[j+1]
    mulpd %xmm2, %xmm4              # u1[i]*v1[j..]
    movupd (%r13,%r14,8), %xmm5     # A[i][j..]
    addpd %xmm4, %xmm5
    movupd (%r9,%r14,8), %xmm6      # v2[j..]
    mulpd %xmm3, %xmm6              # u2[i]*v2[j..]
    addpd %xmm6, %xmm5
    movupd %xmm5, (%r13,%r14,8)
    movq %r15, %r14
    jmp .Lp1_jpair

.Lp1_jtail:
    cmpq %rdi, %r14
    jge .Lp1_inext
    movsd (%rcx,%r14,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r13,%r14,8), %xmm5
    addsd %xmm4, %xmm5
    movsd (%r9,%r14,8), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r13,%r14,8)
    incq %r14
    jmp .Lp1_jtail

.Lp1_inext:
    addq %rbp, %r13
    incq %r12
    jmp .Lp1_i
.Lp1_done:

    # ------------------------------------------------------------------
    # Phase 2: x[i] = x[i] + beta * sum_j A[j][i]*y[j]
    # Computed row-wise: for each j, x[0..n) += (beta*y[j]) * A[j][0..n)
    # ------------------------------------------------------------------
    xorl %r12d, %r12d
    movq %rsi, %r13
.Lp2_j:
    cmpq %rdi, %r12
    jge .Lp2_done

    movsd (%rax,%r12,8), %xmm2
    mulsd %xmm1, %xmm2              # beta*y[j]
    unpcklpd %xmm2, %xmm2

    xorl %r14d, %r14d
.Lp2_ipair:
    leaq 2(%r14), %r15
    cmpq %rdi, %r15
    ja .Lp2_itail
    movupd (%r13,%r14,8), %xmm4     # A[j][i..]
    mulpd %xmm2, %xmm4
    movupd (%r11,%r14,8), %xmm5     # x[i..]
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r11,%r14,8)
    movq %r15, %r14
    jmp .Lp2_ipair

.Lp2_itail:
    cmpq %rdi, %r14
    jge .Lp2_inext
    movsd (%r13,%r14,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r11,%r14,8), %xmm4
    movsd %xmm4, (%r11,%r14,8)
    incq %r14
    jmp .Lp2_itail

.Lp2_inext:
    addq %rbp, %r13
    incq %r12
    jmp .Lp2_j
.Lp2_done:

    # ------------------------------------------------------------------
    # Phase 3: x[i] = x[i] + z[i]
    # ------------------------------------------------------------------
    xorl %r12d, %r12d
.Lp3_i:
    cmpq %rdi, %r12
    jge .Lp3_done
    movsd (%r11,%r12,8), %xmm2
    addsd (%rbx,%r12,8), %xmm2
    movsd %xmm2, (%r11,%r12,8)
    incq %r12
    jmp .Lp3_i
.Lp3_done:

    # ------------------------------------------------------------------
    # Phase 4: w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
    # ------------------------------------------------------------------
    xorl %r12d, %r12d
    movq %rsi, %r13
.Lp4_i:
    cmpq %rdi, %r12
    jge .Lp4_done

    xorpd %xmm4, %xmm4              # packed accumulator
    xorl %r14d, %r14d
.Lp4_jpair:
    leaq 2(%r14), %r15
    cmpq %rdi, %r15
    ja .Lp4_jtail
    movupd (%r13,%r14,8), %xmm5     # A[i][j..]
    movupd (%r11,%r14,8), %xmm6     # x[j..]
    mulpd %xmm6, %xmm5
    addpd %xmm5, %xmm4
    movq %r15, %r14
    jmp .Lp4_jpair

.Lp4_jtail:
    cmpq %rdi, %r14
    jge .Lp4_hsum
    movsd (%r13,%r14,8), %xmm5
    mulsd (%r11,%r14,8), %xmm5
    addsd %xmm5, %xmm4
    incq %r14
    jmp .Lp4_jtail

.Lp4_hsum:
    movapd %xmm4, %xmm5
    unpckhpd %xmm5, %xmm5
    addsd %xmm5, %xmm4              # low lane = dot product
    mulsd %xmm0, %xmm4              # alpha * dot
    addsd (%r10,%r12,8), %xmm4      # + w[i]
    movsd %xmm4, (%r10,%r12,8)

    addq %rbp, %r13
    incq %r12
    jmp .Lp4_i
.Lp4_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
