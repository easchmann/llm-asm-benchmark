# gemver: PolyBench-style kernel for x86-64 Linux (SysV ABI), GNU as, AT&T syntax.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register arguments: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# Stack arguments (after return address): w, x, y, z
#
# Steps:
#   1. A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2. x[i]    += beta * sum_j A[j][i]*y[j];  x[i] += z[i]
#   3. w[i]    += alpha * sum_j A[i][j]*x[j]
#
# Uses SSE2 only (2-wide packed doubles plus a scalar tail). No calls.

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack arguments: after 6 pushes, w=56, x=64, y=72, z=80 (%rsp)
    movq 56(%rsp), %r10          # w
    movq 64(%rsp), %r11          # x
    movq 72(%rsp), %rbp          # y
    movq 80(%rsp), %r12          # z

    testq %rdi, %rdi
    jle   .Ldone

    # xmm14 = (alpha, alpha), xmm15 = (beta, beta)
    unpcklpd %xmm0, %xmm0
    movapd   %xmm0, %xmm14
    unpcklpd %xmm1, %xmm1
    movapd   %xmm1, %xmm15

    movq %rdi, %r15
    shlq $3, %r15               # r15 = row stride in bytes = n*8

    movq %rdi, %rax
    andq $-2, %rax              # rax = n & ~1 (vector bound), kept constant

    # ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
    movq %rsi, %rbx             # row pointer for A
    xorl %r13d, %r13d           # i = 0
.Lrow1:
    cmpq %rdi, %r13
    jge  .Lstep1_done
    movsd (%rdx,%r13,8), %xmm2  # u1[i]
    unpcklpd %xmm2, %xmm2       # (u1i, u1i)
    movsd (%r8,%r13,8), %xmm3   # u2[i]
    unpcklpd %xmm3, %xmm3       # (u2i, u2i)
    xorl %r14d, %r14d           # j = 0
.Lj1v:
    cmpq %rax, %r14
    jge  .Lj1s
    movupd (%rcx,%r14,8), %xmm4 # v1[j..j+1]
    mulpd  %xmm2, %xmm4         # u1i*v1
    movupd (%rbx,%r14,8), %xmm5 # A[i][j..j+1]
    addpd  %xmm4, %xmm5
    movupd (%r9,%r14,8), %xmm6  # v2[j..j+1]
    mulpd  %xmm3, %xmm6         # u2i*v2
    addpd  %xmm6, %xmm5
    movupd %xmm5, (%rbx,%r14,8)
    addq $2, %r14
    jmp  .Lj1v
.Lj1s:
    cmpq %rdi, %r14
    jge  .Lj1_end
    movsd (%rcx,%r14,8), %xmm4
    mulsd  %xmm2, %xmm4
    movsd (%rbx,%r14,8), %xmm5
    addsd  %xmm4, %xmm5
    movsd (%r9,%r14,8), %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm5
    movsd %xmm5, (%rbx,%r14,8)
.Lj1_end:
    addq %r15, %rbx
    incq %r13
    jmp  .Lrow1
.Lstep1_done:

    # ---------------- Step 2: x += beta * A^T * y ----------------
    movq %rsi, %rbx            # row pointer for A (row j)
    xorl %r13d, %r13d          # j = 0
.Lrow2:
    cmpq %rdi, %r13
    jge  .Lstep2_done
    movsd (%rbp,%r13,8), %xmm2 # y[j]
    mulsd  %xmm15, %xmm2       # t = beta*y[j]
    unpcklpd %xmm2, %xmm2      # (t, t)
    xorl %r14d, %r14d          # i = 0
.Lcol2v:
    cmpq %rax, %r14
    jge  .Lcol2s
    movupd (%rbx,%r14,8), %xmm4   # A[j][i..i+1]
    mulpd  %xmm2, %xmm4
    movupd (%r11,%r14,8), %xmm5   # x[i..i+1]
    addpd  %xmm4, %xmm5
    movupd %xmm5, (%r11,%r14,8)
    addq $2, %r14
    jmp  .Lcol2v
.Lcol2s:
    cmpq %rdi, %r14
    jge  .Lcol2_end
    movsd (%rbx,%r14,8), %xmm4
    mulsd  %xmm2, %xmm4
    movsd (%r11,%r14,8), %xmm5
    addsd  %xmm4, %xmm5
    movsd %xmm5, (%r11,%r14,8)
.Lcol2_end:
    addq %r15, %rbx
    incq %r13
    jmp  .Lrow2
.Lstep2_done:

    # x[i] += z[i]
    xorl %r13d, %r13d
.Lzloop:
    cmpq %rdi, %r13
    jge  .Lzdone
    movsd (%r11,%r13,8), %xmm4
    addsd (%r12,%r13,8), %xmm4
    movsd %xmm4, (%r11,%r13,8)
    incq %r13
    jmp  .Lzloop
.Lzdone:

    # ---------------- Step 3: w += alpha * A * x ----------------
    movq %rsi, %rbx            # row pointer for A (row i)
    xorl %r13d, %r13d          # i = 0
.Lrow3:
    cmpq %rdi, %r13
    jge  .Lstep3_done
    xorpd %xmm2, %xmm2         # packed accumulator
    xorl %r14d, %r14d          # j = 0
.Ldot_v:
    cmpq %rax, %r14
    jge  .Ldot_s
    movupd (%rbx,%r14,8), %xmm4   # A[i][j..j+1]
    movupd (%r11,%r14,8), %xmm5   # x[j..j+1]
    mulpd  %xmm5, %xmm4
    addpd  %xmm4, %xmm2
    addq $2, %r14
    jmp  .Ldot_v
.Ldot_s:
    # horizontal sum of the two lanes into the low lane
    movapd   %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd    %xmm3, %xmm2
    cmpq %rdi, %r14
    jge  .Ldot_end
    movsd (%rbx,%r14,8), %xmm4
    mulsd (%r11,%r14,8), %xmm4
    addsd %xmm4, %xmm2
.Ldot_end:
    mulsd  %xmm14, %xmm2                  # alpha * (A*x)_i
    addsd  (%r10,%r13,8), %xmm2           # + w[i]
    movsd  %xmm2, (%r10,%r13,8)
    addq %r15, %rbx
    incq %r13
    jmp  .Lrow3
.Lstep3_done:

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
