.file "gemver.S"
.text

.globl gemver
.type gemver, @function

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %rbx          # n
    movsd %xmm0, -8(%rbp)    # alpha
    movsd %xmm1, -16(%rbp)   # beta
    movq %rsi, %r12          # A
    movq %rdx, %r13          # u1
    movq %rcx, %r14          # v1
    movq %r8, %r15           # u2
    movq %r9, -24(%rbp)      # v2
    movq 8(%rbp), %rax
    movq %rax, -32(%rbp)     # w
    movq 16(%rbp), %rax
    movq %rax, -40(%rbp)     # x
    movq 24(%rbp), %rax
    movq %rax, -48(%rbp)     # y
    movq 32(%rbp), %rax
    movq %rax, -56(%rbp)     # z

    # ============ STEP 1: A = A + u1*v1^T + u2*v2^T ============
    xorq %r8, %r8            # i = 0
.L1_i:
    movq %r8, %rcx
    imulq %rbx, %rcx         # i*n
    movsd (%r13,%r8,8), %xmm4    # u1[i]
    movsd (%r15,%r8,8), %xmm5    # u2[i]

    xorq %r9, %r9            # j = 0
.L1_j:
    movq %rcx, %rdx
    addq %r9, %rdx           # index = i*n + j
    movsd (%r12,%rdx,8), %xmm0   # A[i,j]

    # add u1[i]*v1[j]
    movsd (%r14,%r9,8), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0

    # add u2[i]*v2[j]
    movq -24(%rbp), %rax
    movsd (%rax,%r9,8), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%r12,%rdx,8)
    incq %r9
    cmpq %rbx, %r9
    jb .L1_j

    incq %r8
    cmpq %rbx, %r8
    jb .L1_i

    # ============ STEP 2: x = x + beta * A^T * y + z ============
    movsd -16(%rbp), %xmm6   # beta
    movq -40(%rbp), %r11     # x pointer
    movq -48(%rbp), %rsi     # y pointer
    movq -56(%rbp), %rdi     # z pointer

    xorq %r8, %r8            # i = 0
.L2_i:
    movsd (%rdi,%r8,8), %xmm0   # z[i]

    xorpd %xmm1, %xmm1       # sum = 0
    xorq %r9, %r9            # j = 0
.L2_j:
    movq %r9, %r10
    imulq %rbx, %r10
    addq %r8, %r10           # j*n + i
    movsd (%r12,%r10,8), %xmm2   # A[j,i]
    mulsd (%rsi,%r9,8), %xmm2
    addsd %xmm2, %xmm1
    incq %r9
    cmpq %rbx, %r9
    jb .L2_j

    mulsd %xmm6, %xmm1       # beta * sum
    addsd %xmm1, %xmm0       # z[i] + beta*sum
    movsd %xmm0, (%r11,%r8,8)
    incq %r8
    cmpq %rbx, %r8
    jb .L2_i

    # ============ STEP 3: w = w + alpha * A * x_new ============
    movsd -8(%rbp), %xmm5    # alpha
    movq %r12, %r13          # save A pointer in r13 (r12 will be overwritten)
    movq -32(%rbp), %r12     # w pointer
    movq -40(%rbp), %rsi     # x_new pointer

    xorq %r8, %r8            # i = 0
.L3_i:
    xorpd %xmm1, %xmm1       # sum = 0
    movq %r8, %rcx
    imulq %rbx, %rcx         # i*n
    xorq %r9, %r9            # j = 0
.L3_j:
    movq %rcx, %rdx
    addq %r9, %rdx
    movsd (%r13,%rdx,8), %xmm0   # A[i,j]
    mulsd (%rsi,%r9,8), %xmm0    # A[i,j] * x[j]
    addsd %xmm0, %xmm1
    incq %r9
    cmpq %rbx, %r9
    jb .L3_j

    mulsd %xmm5, %xmm1       # alpha * sum
    movsd (%r12,%r8,8), %xmm0   # w[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%r8,8)

    incq %r8
    cmpq %rbx, %r8
    jb .L3_i

    # Cleanup and return
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
