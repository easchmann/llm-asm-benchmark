    .text
    .globl bicg
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# A is n x m, row-major: A[i*m + j]
# s[j] = sum_i A[i*m + j] * r[i]   (A^T * r)
# q[i] = sum_j A[i*m + j] * p[j]   (A * p)
bicg:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers for stability
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %rbx          # A
    movq %rcx, %rbp          # s
    movq %r8, %r14           # q
    movq %r9, %r15           # p

    # Load r (7th argument) from stack
    # Entry: rsp -> return address, 7th arg at 8(%rsp)
    # After 6 pushes (48 bytes), 7th arg at 56(%rsp)
    movq 56(%rsp), %rsi      # r

    # Precompute byte step = m * 8 (distance between rows of A)
    movq %r12, %r8
    shlq $3, %r8             # r8 = m*8

    # ---- Compute q = A * p ----
    xorl %r10d, %r10d        # i = 0
.L_q_outer:
    # row_base = A + i*m
    movq %r10, %rax
    imulq %r12, %rax         # i*m
    leaq (%rbx,%rax,8), %rcx # row pointer

    xorpd %xmm0, %xmm0       # sum = 0.0
    xorl %r9d, %r9d          # j = 0
.L_q_inner:
    movsd (%rcx,%r9,8), %xmm1   # A[i*m + j]
    mulsd (%r15,%r9,8), %xmm1   # p[j]
    addsd %xmm1, %xmm0
    incq %r9
    cmpq %r12, %r9
    jl .L_q_inner

    movsd %xmm0, (%r14,%r10,8)  # q[i] = sum
    incq %r10
    cmpq %r13, %r10
    jl .L_q_outer

    # ---- Compute s = A^T * r ----
    xorl %r11d, %r11d        # j = 0
.L_s_outer:
    # ptr = A + j
    leaq (%rbx,%r11,8), %rax # byte pointer to A[0][j]

    xorpd %xmm0, %xmm0       # sum = 0.0
    xorl %r10d, %r10d        # i = 0
.L_s_inner:
    movsd (%rax), %xmm1          # A[i*m + j]
    mulsd (%rsi,%r10,8), %xmm1   # r[i]
    addsd %xmm1, %xmm0
    addq %r8, %rax               # move to next row (add m*8 bytes)
    incq %r10
    cmpq %r13, %r10
    jl .L_s_inner

    movsd %xmm0, (%rbp,%r11,8)   # s[j] = sum
    incq %r11
    cmpq %r12, %r11
    jl .L_s_outer

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
