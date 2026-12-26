.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 calling convention:
#   rdi=n, xmm0=alpha, xmm1=beta
#   rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
#   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

gemver:
    # Save stack args before touching the stack
    movq   8(%rsp),  %r10        # w
    movq   16(%rsp), %r11        # x
    movq   24(%rsp), %r12        # y
    movq   32(%rsp), %r13        # z

    pushq  %rbp
    movq   %rsp, %rbp
    subq   $96, %rsp

    # Save all parameters into the frame
    movq   %rdi, -8(%rbp)        # n
    movq   %rsi, -16(%rbp)       # A
    movq   %rdx, -24(%rbp)       # u1
    movq   %rcx, -32(%rbp)       # v1
    movq   %r8,  -40(%rbp)       # u2
    movq   %r9,  -48(%rbp)       # v2
    movq   %r10, -56(%rbp)       # w
    movq   %r11, -64(%rbp)       # x
    movq   %r12, -72(%rbp)       # y
    movq   %r13, -80(%rbp)       # z
    # %xmm0 = alpha, %xmm1 = beta (kept in registers)

    # ================================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    movq   -8(%rbp),  %rax       # n
    movq   -16(%rbp), %rbx       # A
    movq   -24(%rbp), %rcx       # u1
    movq   -32(%rbp), %r12       # v1 base
    movq   -40(%rbp), %r8        # u2
    movq   -48(%rbp), %r13       # v2 base
    xorq   %r14, %r14            # i = 0

.Ls1_outer:
    cmpq   %rax, %r14
    jge    .Ls2_start

    # Load and broadcast u1[i], u2[i]
    movq   %r14, %rsi
    salq   $3, %rsi
    movsd  (%rcx,%rsi), %xmm2    # u1[i]
    movsd  (%r8,%rsi),  %xmm3    # u2[i]
    unpcklpd %xmm2, %xmm2        # [u1[i], u1[i]]
    unpcklpd %xmm3, %xmm3        # [u2[i], u2[i]]

    # r10 = &A[i*n]
    movq   %r14, %rsi
    imulq  %rax, %rsi
    salq   $3, %rsi
    leaq   (%rbx,%rsi), %r10

    # Inner loop pointers
    movq   %r12, %rdx            # v1 ptr
    movq   %r13, %r9             # v2 ptr
    movq   %rax, %rsi            # n
    shrq   $1, %rsi              # n/2 pairs
    testl  $1, %eax
    jz     .Ls1_even
    movq   $1, %r15              # odd remainder
    jmp    .Ls1_even
.Ls1_even:
    xorq   %r15, %r15

.Ls1_inner:
    testq  %rsi, %rsi
    jz     .Ls1_rem
    movupd (%rdx), %xmm4         # v1[j], v1[j+1]
    movupd (%r9),  %xmm5         # v2[j], v2[j+1]
    mulpd  %xmm2, %xmm4          # u1[i] * v1
    mulpd  %xmm3, %xmm5          # u2[i] * v2
    addpd  %xmm5, %xmm4          # sum
    movupd (%r10), %xmm5
    addpd  %xmm4, %xmm5
    movupd %xmm5, (%r10)
    addq   $16, %rdx
    addq   $16, %r9
    addq   $16, %r10
    decq   %rsi
    jmp    .Ls1_inner
.Ls1_rem:
    testq  %r15, %r15
    jz     .Ls1_next
    movsd  (%rdx), %xmm4
    movsd  (%r9),  %xmm5
    mulsd  %xmm2, %xmm4
    mulsd  %xmm3, %xmm5
    addsd  %xmm5, %xmm4
    movsd  (%r10), %xmm5
    addsd  %xmm4, %xmm5
    movsd  %xmm5, (%r10)
.Ls1_next:
    incq   %r14
    jmp    .Ls1_outer

    # ================================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Equivalent: for each j, x += beta*y[j] * A[j, :]
    # ================================================================
.Ls2_start:
    movq   -8(%rbp),  %rax       # n
    movq   -16(%rbp), %rbx       # A
    movq   -64(%rbp), %r8        # x
    movq   -72(%rbp), %r9        # y
    xorq   %r14, %r14            # j = 0

.Ls2_outer:
    cmpq   %rax, %r14
    jge    .Ls3_start

    # scalar = beta * y[j]
    movq   %r14, %rsi
    salq   $3, %rsi
    movsd  (%r9,%rsi), %xmm2     # y[j]
    mulsd  %xmm1, %xmm2          # beta * y[j]
    unpcklpd %xmm2, %xmm2

    # r10 = &A[j*n]
    movq   %r14, %rsi
    imulq  %rax, %rsi
    salq   $3, %rsi
    leaq   (%rbx,%rsi), %r10

    movq   %r8, %rdx             # x ptr
    movq   %rax, %rsi
    shrq   $1, %rsi
    testl  $1, %eax
    jz     .Ls2_even
    movq   $1, %r15
    jmp    .Ls2_even
.Ls2_even:
    xorq   %r15, %r15

.Ls2_inner:
    testq  %rsi, %rsi
    jz     .Ls2_rem
    movupd (%r10), %xmm3         # A[j*n+i], A[j*n+i+1]
    mulpd  %xmm2, %xmm3
    movupd (%rdx), %xmm4
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%rdx)
    addq   $16, %r10
    addq   $16, %rdx
    decq   %rsi
    jmp    .Ls2_inner
.Ls2_rem:
    testq  %r15, %r15
    jz     .Ls2_next
    movsd  (%r10), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%rdx), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rdx)
.Ls2_next:
    incq   %r14
    jmp    .Ls2_outer

    # ================================================================
    # Step 3: x[i] += z[i]
    # ================================================================
.Ls3_start:
    movq   -8(%rbp),  %rax       # n
    movq   -64(%rbp), %rdx       # x
    movq   -80(%rbp), %rcx       # z

    movq   %rax, %rsi
    shrq   $1, %rsi
    testl  $1, %eax
    jz     .Ls3_even
    movq   $1, %r15
    jmp    .Ls3_even
.Ls3_even:
    xorq   %r15, %r15

.Ls3_inner:
    testq  %rsi, %rsi
    jz     .Ls3_rem
    movupd (%rcx), %xmm2
    movupd (%rdx), %xmm3
    addpd  %xmm2, %xmm3
    movupd %xmm3, (%rdx)
    addq   $16, %rdx
    addq   $16, %rcx
    decq   %rsi
    jmp    .Ls3_inner
.Ls3_rem:
    testq  %r15, %r15
    jz     .Ls4_start
    movsd  (%rcx), %xmm2
    movsd  (%rdx), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, (%rdx)
    jmp    .Ls4_start

    # ================================================================
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ================================================================
.Ls4_start:
    movq   -8(%rbp),  %rax       # n
    movq   -16(%rbp), %rbx       # A
    movq   -64(%rbp), %r8        # x
    movq   -56(%rbp), %r9        # w
    xorq   %r14, %r14            # i = 0

.Ls4_outer:
    cmpq   %rax, %r14
    jge    .Ls4_done

    # r10 = &A[i*n]
    movq   %r14, %rsi
    imulq  %rax, %rsi
    salq   $3, %rsi
    leaq   (%rbx,%rsi), %r10

    # Dot product of row i with x
    xorpd  %xmm2, %xmm2          # accumulator = 0
    movq   %r8, %rdx             # x ptr
    movq   %rax, %rsi
    shrq   $1, %rsi
    testl  $1, %eax
    jz     .Ls4_even
    movq   $1, %r15
    jmp    .Ls4_even
.Ls4_even:
    xorq   %r15, %r15

.Ls4_inner:
    testq  %rsi, %rsi
    jz     .Ls4_rem
    movupd (%r10), %xmm3         # A[i*n+j], A[i*n+j+1]
    movupd (%rdx), %xmm4         # x[j], x[j+1]
    mulpd  %xmm4, %xmm3
    addpd  %xmm3, %xmm2          # accumulate
    addq   $16, %r10
    addq   $16, %rdx
    decq   %rsi
    jmp    .Ls4_inner
.Ls4_rem:
    testq  %r15, %r15
    jz     .Ls4_horiz
    movsd  (%r10), %xmm3
    movsd  (%rdx), %xmm4
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2

.Ls4_horiz:
    # Horizontal sum: xmm2[0] + xmm2[1]
    movapd %xmm2, %xmm3
    pslldq $8, %xmm3             # xmm3 = [xmm2[1], 0]
    addsd  %xmm3, %xmm2          # xmm2[0] = sum

    # w[i] += alpha * sum
    movq   %r14, %rsi
    salq   $3, %rsi
    mulsd  %xmm0, %xmm2          # alpha * sum
    movsd  (%r9,%rsi), %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, (%r9,%rsi)

    incq   %r14
    jmp    .Ls4_outer
.Ls4_done:

    leave
    ret
