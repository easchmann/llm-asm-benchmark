    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # align stack

    # Load arguments
    movq  %rdi, %r15        # n
    movsd %xmm0, %xmm8      # alpha
    movsd %xmm1, %xmm9      # beta
    movq  %rdx, %r14        # A
    movq  %rcx, %r13        # u1
    movq  %r8, %r12         # v1
    movq  %r9, %r11         # u2
    # v2 = 8(%rbp)  (after pushes: 8+ 6*8 = 56)
    movq  56(%rbp), %r10
    # w  = 64(%rbp)
    movq  64(%rbp), %rbx
    # x  = 72(%rbp)
    movq  72(%rbp), %rcx
    # y  = 80(%rbp)
    movq  80(%rbp), %rdx
    # z  = 88(%rbp)
    movq  88(%rbp), %r9

    # A = A + u1*v1^T + u2*v2^T
    movq  %r15, %rax        # rax = n
    movq  %rax, %rsi        # rsi = n (for loops)
    testq %rax, %rax
    jz    .done

    # First pass: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl  %edi, %edi        # i = 0
.Louter:
    movq  %rdi, %r8         # i
    imulq %r15, %r8         # i*n
    movsd (%r13,%rdi,8), %xmm0   # u1[i]
    movsd (%r11,%rdi,8), %xmm1   # u2[i]

    xorl  %esi, %esi        # j = 0
.Linner:
    movsd (%r12,%rsi,8), %xmm2   # v1[j]
    movsd (%r10,%rsi,8), %xmm3   # v2[j]
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd (%r14,%r8,8), %xmm4    # A[i*n+j]
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r14,%r8,8)

    incq  %rsi
    incq  %r8               # increment address by 1 (double*)
    cmpq  %r15, %rsi
    jl    .Linner

    incq  %rdi
    cmpq  %r15, %rdi
    jl    .Louter

    # Now compute: x = x + beta * A^T * y + z
    # We'll compute A^T*y into a temp vector, but since we can't use malloc,
    # we'll do two passes: compute into a scratch area on stack if n small,
    # but better: do nested loops to compute x after having A updated.

    # Since n is runtime, we need a scratch vector of size n doubles.
    # Allocate on stack: need 8*n bytes, but we don't know n at compile time.
    # We'll compute directly: for each j, x[j] += beta * sum_i A[i*n+j]*y[i] + z[j]
    # That is O(n^2) per step, acceptable.

    # x = x + beta * A^T * y + z
    movq  %r15, %rax
    testq %rax, %rax
    jz    .done

    xorl  %edi, %edi        # j = 0
.Lxloop:
    movsd (%rcx,%rdi,8), %xmm5    # x[j]
    movsd (%r9,%rdi,8), %xmm6     # z[j]
    addsd %xmm6, %xmm5            # x[j] + z[j]

    # compute sum_i A[i*n+j]*y[i]
    xorl  %esi, %esi              # i = 0
    xorpd %xmm7, %xmm7            # sum = 0
.Lrow_sum:
    movq  %rsi, %r8
    imulq %r15, %r8               # i*n
    addq  %rdi, %r8               # i*n + j
    movsd (%r14,%r8,8), %xmm0     # A[i*n+j]
    movsd (%rdx,%rsi,8), %xmm1    # y[i]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7

    incq  %rsi
    cmpq  %r15, %rsi
    jl    .Lrow_sum

    # x[j] += beta * sum
    mulsd %xmm9, %xmm7            # beta*sum
    addsd %xmm7, %xmm5
    movsd %xmm5, (%rcx,%rdi,8)    # store back x[j]

    incq  %rdi
    cmpq  %r15, %rdi
    jl    .Lxloop

    # Now w = w + alpha * A * x   (with updated A and x)
    movq  %r15, %rax
    testq %rax, %rax
    jz    .done

    xorl  %edi, %edi        # i = 0
.Lwloop:
    movsd (%rbx,%rdi,8), %xmm5    # w[i]
    # compute sum_i' A[i*n + j] * x[j]
    xorl  %esi, %esi              # j = 0
    xorpd %xmm7, %xmm7            # sum = 0
.Lw_sum:
    movq  %rdi, %r8
    imulq %r15, %r8               # i*n
    addq  %rsi, %r8               # i*n + j
    movsd (%r14,%r8,8), %xmm0     # A[i*n+j]
    movsd (%rcx,%rsi,8), %xmm1    # x[j]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7

    incq  %rsi
    cmpq  %r15, %rsi
    jl    .Lw_sum

    # w[i] += alpha * sum
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, (%rbx,%rdi,8)

    incq  %rdi
    cmpq  %r15, %rdi
    jl    .Lwloop

.done:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size gemver, .-gemver
