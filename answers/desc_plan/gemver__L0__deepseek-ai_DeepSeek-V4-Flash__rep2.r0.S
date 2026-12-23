    .text
    .globl gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register usage:
#   rdi = n
#   rsi = alpha (in xmm0)
#   rdx = beta  (in xmm1)
#   rcx = A
#   r8  = u1
#   r9  = v1
#   r10 = u2
#   r11 = v2
#   r12 = w
#   r13 = x
#   r14 = y
#   r15 = z
#   rbx = loop counter / temporary
#   rbp = loop counter / temporary

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments
    movq  16(%rsp), %r10      # u2
    movq  24(%rsp), %r11      # v2
    movq  32(%rsp), %r12      # w
    movq  40(%rsp), %r13      # x
    movq  48(%rsp), %r14      # y
    movq  56(%rsp), %r15      # z

    # Move alpha and beta to persistent registers
    vmovsd %xmm0, %xmm8       # alpha
    vmovsd %xmm1, %xmm9       # beta

    # Save n in a callee-saved register (r15 is used for z, so use rbp later)
    movq %rdi, %rbp           # save n in rbp

    # ================= Phase 1: Update A =================
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq %rbx, %rbx           # i = 0
.L_phase1_outer:
    cmpq %rbp, %rbx
    jge .L_phase1_done

    # i in rbx, n in rbp
    movq %rbx, %rax
    imulq %rbp, %rax          # rax = i*n

    # Load u1[i], u2[i]
    leaq (%r8,%rbx,8), %rsi   # &u1[i]
    vmovsd (%rsi), %xmm10     # u1[i]
    leaq (%r10,%rbx,8), %rsi  # &u2[i]
    vmovsd (%rsi), %xmm11     # u2[i]

    # A_row = A + i*n*8
    leaq (%rcx,%rax,8), %rdi  # A_row

    # Inner loop j counter in rsi
    xorq %rsi, %rsi           # j = 0

.L_phase1_inner:
    cmpq %rbp, %rsi
    jge .L_phase1_next_i

    # Check if we can do vector of 4 (j+3 < n)
    movq %rbp, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jl .L_phase1_scalar

    # Vector path: j .. j+3
    leaq (%r9,%rsi,8), %rax   # &v1[j]
    vmovupd (%rax), %ymm0     # v1[j..j+3]
    leaq (%r11,%rsi,8), %rax  # &v2[j]
    vmovupd (%rax), %ymm1     # v2[j..j+3]

    vbroadcastsd %xmm10, %ymm2  # u1[i] broadcast
    vbroadcastsd %xmm11, %ymm3  # u2[i] broadcast

    # compute u1[i]*v1 + u2[i]*v2
    vmulpd %ymm0, %ymm2, %ymm4
    vmulpd %ymm1, %ymm3, %ymm5
    vaddpd %ymm4, %ymm5, %ymm6

    # load A[i*n+j..j+3]
    leaq (%rdi,%rsi,8), %rax
    vmovupd (%rax), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rax)

    addq $4, %rsi
    jmp .L_phase1_inner

.L_phase1_scalar:
    # scalar tail (j .. n-1)
    leaq (%r9,%rsi,8), %rax   # &v1[j]
    vmovsd (%rax), %xmm0
    leaq (%r11,%rsi,8), %rax  # &v2[j]
    vmovsd (%rax), %xmm1

    vmulsd %xmm10, %xmm0, %xmm0
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    leaq (%rdi,%rsi,8), %rax  # &A[i*n+j]
    vmovsd (%rax), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)

    incq %rsi
    jmp .L_phase1_inner

.L_phase1_next_i:
    incq %rbx
    jmp .L_phase1_outer

.L_phase1_done:
    # ================= Phase 2: x += beta * A^T * y =================
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     x[i] += beta * A[j*n+i] * y[j]
    xorq %rbx, %rbx           # i = 0
.L_phase2_outer:
    cmpq %rbp, %rbx
    jge .L_phase2_done

    # Load x[i] into xmm10
    leaq (%r13,%rbx,8), %rax
    vmovsd (%rax), %xmm10     # current x[i]

    # Inner loop over j
    xorq %rsi, %rsi           # j = 0
.L_phase2_inner:
    cmpq %rbp, %rsi
    jge .L_phase2_next_i

    # Compute A[j*n + i] address
    movq %rsi, %rax
    imulq %rbp, %rax          # j*n
    addq %rbx, %rax           # j*n + i
    leaq (%rcx,%rax,8), %rdi  # &A[j*n+i]

    vmovsd (%rdi), %xmm0      # A[j*n+i]
    leaq (%r14,%rsi,8), %rdi  # &y[j]
    vmovsd (%rdi), %xmm1      # y[j]

    vmulsd %xmm0, %xmm1, %xmm0 # A*y
    vmulsd %xmm9, %xmm0, %xmm0 # *beta
    vaddsd %xmm10, %xmm0, %xmm10

    incq %rsi
    jmp .L_phase2_inner

.L_phase2_next_i:
    leaq (%r13,%rbx,8), %rax
    vmovsd %xmm10, (%rax)     # store x[i]
    incq %rbx
    jmp .L_phase2_outer

.L_phase2_done:
    # ================= Phase 3: x += z =================
    # simple vector loop
    xorq %rbx, %rbx           # i = 0
    movq %rbp, %rax
    subq $4, %rax
    cmpq %rax, %rbx
    jge .L_phase3_tail       # if n < 4

.L_phase3_vec:
    leaq (%r13,%rbx,8), %rdi  # &x[i]
    vmovupd (%rdi), %ymm0
    leaq (%r15,%rbx,8), %rsi  # &z[i]
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    addq $4, %rbx
    movq %rbp, %rax
    subq $4, %rax
    cmpq %rax, %rbx
    jl .L_phase3_vec

.L_phase3_tail:
    cmpq %rbp, %rbx
    jge .L_phase3_done
    leaq (%r13,%rbx,8), %rdi
    vmovsd (%rdi), %xmm0
    leaq (%r15,%rbx,8), %rsi
    vmovsd (%rsi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    incq %rbx
    jmp .L_phase3_tail

.L_phase3_done:
    # ================= Phase 4: w += alpha * A * x =================
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     w[i] += alpha * A[i*n+j] * x[j]
    xorq %rbx, %rbx           # i = 0
.L_phase4_outer:
    cmpq %rbp, %rbx
    jge .L_phase4_done

    # Load w[i]
    leaq (%r12,%rbx,8), %rax
    vmovsd (%rax), %xmm10     # w[i] accumulator

    # A_row = A + i*n*8
    movq %rbx, %rax
    imulq %rbp, %rax
    leaq (%rcx,%rax,8), %rdi

    # Inner loop j
    xorq %rsi, %rsi           # j = 0
.L_phase4_inner:
    cmpq %rbp, %rsi
    jge .L_phase4_next_i

    # Check vector path (j+3 < n)
    movq %rbp, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jl .L_phase4_scalar

    # Vector: load A[i*n+j..j+3], x[j..j+3]
    leaq (%rdi,%rsi,8), %rax
    vmovupd (%rax), %ymm0     # A
    leaq (%r13,%rsi,8), %rax
    vmovupd (%rax), %ymm1     # x
    vbroadcastsd %xmm8, %ymm2 # alpha

    vmulpd %ymm1, %ymm0, %ymm3
    vmulpd %ymm2, %ymm3, %ymm3

    # reduce ymm3 to scalar add to xmm10
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovsd %xmm3, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10

    addq $4, %rsi
    jmp .L_phase4_inner

.L_phase4_scalar:
    leaq (%rdi,%rsi,8), %rax
    vmovsd (%rax), %xmm0      # A[i*n+j]
    leaq (%r13,%rsi,8), %rax
    vmovsd (%rax), %xmm1      # x[j]
    vmulsd %xmm8, %xmm0, %xmm0 # alpha*A
    vmulsd %xmm1, %xmm0, %xmm0 # *x[j]
    vaddsd %xmm0, %xmm10, %xmm10

    incq %rsi
    jmp .L_phase4_inner

.L_phase4_next_i:
    leaq (%r12,%rbx,8), %rax
    vmovsd %xmm10, (%rax)     # store w[i]
    incq %rbx
    jmp .L_phase4_outer

.L_phase4_done:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
