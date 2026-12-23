# gemver for x86-64 Linux, GNU as, AT&T syntax, System V ABI.
# Uses SSE2 only (packed doubles with scalar tails). No calls, no AVX-512.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use:
#   rbx = n            r12 = A           r13 = u1         r14 = v1
#   r15 = u2           rbp = v2          xmm14 = beta     xmm15 = alpha
#   Stack args (after 6 pushes): w = 56(%rsp), x = 64(%rsp),
#                                y = 72(%rsp), z = 80(%rsp)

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

    movq %rdi, %rbx            # n
    movq %rsi, %r12            # A
    movq %rdx, %r13            # u1
    movq %rcx, %r14            # v1
    movq %r8,  %r15            # u2
    movq %r9,  %rbp            # v2

    movapd %xmm0, %xmm15       # alpha (broadcast)
    unpcklpd %xmm15, %xmm15
    movapd %xmm1, %xmm14       # beta (broadcast)
    unpcklpd %xmm14, %xmm14

    # ------------------------------------------------------------
    # Step 1: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq %rax, %rax            # i = 0
.Lr1:
    cmpq %rbx, %rax
    jge  .Ls1done
    movsd (%r13,%rax,8), %xmm2
    unpcklpd %xmm2, %xmm2      # xmm2 = {u1[i], u1[i]}
    movsd (%r15,%rax,8), %xmm3
    unpcklpd %xmm3, %xmm3      # xmm3 = {u2[i], u2[i]}
    movq %rax, %r11
    imulq %rbx, %r11
    leaq (%r12,%r11,8), %r11   # r11 = &A[i][0]
    xorq %r8, %r8              # j = 0
.Lc1:
    leaq 2(%r8), %rsi
    cmpq %rbx, %rsi
    jg   .Lc1t
    movupd (%r11,%r8,8), %xmm0 # A[i][j..j+1]
    movupd (%r14,%r8,8), %xmm1 # v1[j..j+1]
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movupd (%rbp,%r8,8), %xmm1 # v2[j..j+1]
    mulpd %xmm3, %xmm1
    addpd %xmm1, %xmm0
    movupd %xmm0, (%r11,%r8,8)
    movq %rsi, %r8
    jmp  .Lc1
.Lc1t:
    cmpq %rbx, %r8
    jge  .Lc1e
    movsd (%r11,%r8,8), %xmm0
    movsd (%r14,%r8,8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd (%rbp,%r8,8), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%r8,8)
.Lc1e:
    incq %rax
    jmp  .Lr1
.Ls1done:

    # ------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Vectorized across i (two columns at a time). For each i the
    # sum runs over j in ascending order.
    # ------------------------------------------------------------
    movq 72(%rsp), %r11        # y
    xorq %rax, %rax            # i = 0
.Lp2:
    leaq 2(%rax), %rcx
    cmpq %rbx, %rcx
    jg   .Ls2
    xorpd %xmm0, %xmm0         # acc = {0, 0}
    leaq (%r12,%rax,8), %rsi   # &A[0][i]
    movq %r11, %rdi            # &y[0]
    movq %rbx, %rcx            # j counter = n
    leaq (,%rbx,8), %rdx       # row stride in bytes
.Lj2:
    movsd (%rdi), %xmm1
    unpcklpd %xmm1, %xmm1      # {y[j], y[j]}
    movupd (%rsi), %xmm2       # {A[j][i], A[j][i+1]}
    mulpd %xmm1, %xmm2
    addpd %xmm2, %xmm0
    addq $8, %rdi
    addq %rdx, %rsi
    decq %rcx
    jnz  .Lj2
    movq 64(%rsp), %r10        # x
    mulpd %xmm14, %xmm0        # beta * acc
    movupd (%r10,%rax,8), %xmm3
    addpd %xmm0, %xmm3
    movupd %xmm3, (%r10,%rax,8)
    addq $2, %rax
    jmp  .Lp2
.Ls2:
    cmpq %rbx, %rax
    jge  .Ldone2
    xorpd %xmm0, %xmm0
    leaq (%r12,%rax,8), %rsi
    movq %r11, %rdi
    movq %rbx, %rcx
    leaq (,%rbx,8), %rdx
.Lj2s:
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    addq $8, %rdi
    addq %rdx, %rsi
    decq %rcx
    jnz  .Lj2s
    movq 64(%rsp), %r10
    mulsd %xmm14, %xmm0
    movsd (%r10,%rax,8), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%r10,%rax,8)
.Ldone2:

    # ------------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ------------------------------------------------------------
    movq 64(%rsp), %r10        # x
    movq 80(%rsp), %r11        # z
    xorq %rax, %rax
.Lp3:
    leaq 2(%rax), %rcx
    cmpq %rbx, %rcx
    jg   .Ls3
    movupd (%r10,%rax,8), %xmm0
    movupd (%r11,%rax,8), %xmm1
    addpd %xmm1, %xmm0
    movupd %xmm0, (%r10,%rax,8)
    addq $2, %rax
    jmp  .Lp3
.Ls3:
    cmpq %rbx, %rax
    jge  .Ldone3
    movsd (%r10,%rax,8), %xmm0
    addsd (%r11,%rax,8), %xmm0
    movsd %xmm0, (%r10,%rax,8)
.Ldone3:

    # ------------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # Row-wise dot product, two-lane partial sums (the summation
    # order differs from a strictly sequential loop).
    # ------------------------------------------------------------
    movq 56(%rsp), %r10        # w
    movq 64(%rsp), %r11        # x
    xorq %rax, %rax            # i = 0
.Lr4:
    cmpq %rbx, %rax
    jge  .Ldone4
    movq %rax, %rsi
    imulq %rbx, %rsi
    leaq (%r12,%rsi,8), %rsi   # &A[i][0]
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx            # j = 0
.Lj4:
    leaq 2(%rcx), %rdx
    cmpq %rbx, %rdx
    jg   .Lj4t
    movupd (%rsi,%rcx,8), %xmm1
    movupd (%r11,%rcx,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movq %rdx, %rcx
    jmp  .Lj4
.Lj4t:
    cmpq %rbx, %rcx
    jge  .Lj4done
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%r11,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
.Lj4done:
    movapd %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1      # high lane -> low lane
    addsd %xmm1, %xmm0         # sum of both lanes
    mulsd %xmm15, %xmm0        # alpha * sum
    movsd (%r10,%rax,8), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%r10,%rax,8)
    incq %rax
    jmp  .Lr4
.Ldone4:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
