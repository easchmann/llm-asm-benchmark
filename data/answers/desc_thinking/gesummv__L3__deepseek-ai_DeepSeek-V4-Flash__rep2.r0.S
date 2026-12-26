.globl gesummv
    .text

gesummv:
    # System V AMD64 ABI:
    #   rdi = n (long)
    #   xmm0 = alpha (double)
    #   xmm1 = beta (double)
    #   rsi = A (const double*)
    #   rdx = B (const double*)
    #   rcx = tmp (double*)
    #   r8  = x (const double*)
    #   r9  = y (double*)
    #
    # We compute:
    #   tmp[i] = sum_j A[i,j] * x[j]   (matrix-vector product)
    #   y[i] = alpha * tmp[i] + beta * sum_j B[i,j] * x[j]
    #
    # We can do this in two passes:
    #   Pass 1: tmp = A * x
    #   Pass 2: t2 = B * x, then y = alpha*tmp + beta*t2 (could reuse tmp? but not needed)
    # We are allowed to use tmp for an intermediate, but we'll do two separate loops.
    #
    # Approach: for each row i, compute dot product of A[i,*] with x, store in tmp[i].
    # Then compute dot product of B[i,*] with x, and combine to y[i].
    #
    # Since n is runtime, we use dynamic loop counts.
    # We use SSE2/AVX2: we'll use double precision packed and scalar as needed.

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp          # align stack (after pushing 6 regs, we have 8 bytes, total 64? Actually 6*8=48, plus rsp alignment: need 16-byte alignment before call? We won't call, but for correctness we align.
    # We'll not need stack for local vars, but we need to save callee-saved registers and maybe use some.

    mov %rdi, %r10        # r10 = n
    test %r10, %r10
    jle .L_done           # if n <= 0, nothing to do (though n>=1 per spec)

    # We'll use r11 as index for rows, r12 as inner counter, r13 as pointer to A row, r14 to B row, r15 for x pointer.
    # We'll also use rbp for tmp pointer, but we have rcx already, we'll use it directly.
    # Use r9 for y, we need it not clobbered, but we'll use it directly.

    # Pass 1: compute tmp = A * x
    xor %r11d, %r11d      # i = 0
.L_row_A:
    mov %r11, %rax        # i
    imul %r10, %rax       # i*n
    lea (%rsi,%rax,8), %r13  # ptr to A[i,0]
    # dot product with x[0..n-1]
    xor %r12d, %r12d      # j = 0
    xorpd %xmm2, %xmm2    # sum = 0.0
.L_dot_A:
    movsd (%r13,%r12,8), %xmm3
    movsd (%r8,%r12,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %r12
    cmp %r10, %r12
    jl .L_dot_A
    movsd %xmm2, (%rcx,%r11,8)   # tmp[i] = sum
    inc %r11
    cmp %r10, %r11
    jl .L_row_A

    # Pass 2: compute y = alpha*tmp + beta*(B*x)
    xor %r11d, %r11d      # i = 0
    movsd %xmm0, %xmm5    # alpha (can't use xmm0 later? we will need it, but we can keep in xmm5)
    movsd %xmm1, %xmm6    # beta

.L_row_B:
    mov %r11, %rax
    imul %r10, %rax
    lea (%rdx,%rax,8), %r13  # ptr to B[i,0]
    # dot product B*x
    xor %r12d, %r12d
    xorpd %xmm7, %xmm7    # sumB = 0.0
.L_dot_B:
    movsd (%r13,%r12,8), %xmm3
    movsd (%r8,%r12,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm7
    inc %r12
    cmp %r10, %r12
    jl .L_dot_B

    # combine: y[i] = alpha * tmp[i] + beta * sumB
    movsd (%rcx,%r11,8), %xmm0    # tmp[i]
    mulsd %xmm5, %xmm0            # alpha * tmp[i]
    mulsd %xmm6, %xmm7            # beta * sumB
    addsd %xmm7, %xmm0            # alpha*tmp + beta*sumB
    movsd %xmm0, (%r9,%r11,8)     # y[i] = result

    inc %r11
    cmp %r10, %r11
    jl .L_row_B

.L_done:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gesummv, .-gesummv
