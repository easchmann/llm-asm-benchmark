    .globl bicg
    .type bicg, @function
bicg:
    # Arguments (System V):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    pushq %rbp
    # 8 pushes = 64 bytes
    # Original [rsp+8] = r. After 8 pushes, new rsp = old rsp - 64.
    # Old rsp+8 = new rsp + 64 + 8 = new rsp + 72.
    # So r is at [rsp+72].

    movq 72(%rsp), %rbp    # r pointer

    movq %rdi, %r12     # m
    movq %rsi, %r13     # n
    movq %rdx, %r14     # A
    movq %rcx, %r15     # s
    movq %r8, %rbx      # q
    movq %r9, %r10      # p

    # Zero out s[0..m-1]
    xorq %rcx, %rcx     # index
    testq %r12, %r12
    jle .Lzero_done
.Lzero_s:
    xorps %xmm0, %xmm0
    movsd %xmm0, 8(%r15, %rcx, 8)
    incq %rcx
    cmpq %r12, %rcx
    jl .Lzero_s
.Lzero_done:

    # Main loop: for i = 0 to n-1
    xorq %rcx, %rcx     # i = 0
    testq %r13, %r13
    jle .Lend_outer
.Louter:

    # Compute &A[i][0] = A + i * m * 8
    movq %rcx, %rax
    imulq %r12, %rax    # rax = i * m
    shlq $3, %rax       # rax = i * m * 8
    addq %r14, %rax     # rax = &A[i][0]

    # Load r[i]
    movsd 8(%rbp, %rcx, 8), %xmm0  # xmm0 = r[i]

    # Initialize accumulator for q[i]
    xorpd %xmm1, %xmm1

    # Inner loop: for j = 0 to m-1
    xorq %rdx, %rdx     # j = 0
    testq %r12, %r12
    jle .Linner_done
.Linner:

    # A[i][j] is at rax + 8*j
    movsd 8(%rax, %rdx, 8), %xmm2  # xmm2 = A[i][j]

    # Load p[j]
    movsd 8(%r10, %rdx, 8), %xmm3  # xmm3 = p[j]

    # q[i] += A[i][j] * p[j]
    mulsd %xmm3, %xmm2   # xmm2 = A[i][j] * p[j]
    addsd %xmm2, %xmm1   # xmm1 += A[i][j] * p[j]

    # s[j] += A[i][j] * r[i]
    # First compute A[i][j] * r[i]
    movsd 8(%rax, %rdx, 8), %xmm4  # reload A[i][j] into xmm4
    mulsd %xmm0, %xmm4   # xmm4 = A[i][j] * r[i]

    # Load s[j], add, store
    movsd 8(%r15, %rdx, 8), %xmm3  # xmm3 = s[j]
    addsd %xmm4, %xmm3   # xmm3 = s[j] + A[i][j] * r[i]
    movsd %xmm3, 8(%r15, %rdx, 8)  # store back

    incq %rdx
    cmpq %r12, %rdx
    jl .Linner

.Linner_done:
    # Store q[i]
    movsd %xmm1, 8(%rbx, %rcx, 8)

    incq %rcx
    cmpq %r13, %rcx
    jl .Louter

.Lend_outer:
    popq %rbp
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size bicg, .-bicg
