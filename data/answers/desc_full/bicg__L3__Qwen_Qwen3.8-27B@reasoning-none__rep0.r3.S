.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A (n x m, row-major)
    # %rcx = s (m elements, output)
    # %r8  = q (n elements, output)
    # %r9  = p (m elements)
    # %r10 = r (n elements)

    # We need to compute:
    # s = A^T * r  (s has m elements)
    # q = A * p    (q has n elements)

    # Save callee-saved registers we'll use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11

    # Set up:
    # m = %rdi, n = %rsi
    # A = %rdx, s = %rcx, q = %r8, p = %r9, r = %r10

    # Initialize s[0..m-1] to 0
    movq %rdi, %r12  # r12 = m
    xorq %r11, %r11  # r11 = 0 (index)
    movq %rcx, %r13  # r13 = s

    # Zero out s using scalar stores
    xorpd %xmm7, %xmm7  # Load 0.0
1:  # init_s_loop
    cmpq %r12, %r11
    jge 2f
    movsd %xmm7, (%r13)
    addq $8, %r13
    incq %r11
    jmp 1b
2:

    # Initialize q[0..n-1] to 0
    movq %rsi, %r12  # r12 = n
    xorq %r11, %r11
    movq %r8, %r13   # r13 = q

3:  # init_q_loop
    cmpq %r12, %r11
    jge 4f
    movsd %xmm7, (%r13)
    addq $8, %r13
    incq %r11
    jmp 3b
4:

    # Now main loop: for i = 0 to n-1
    #   r_i = r[i]
    #   acc = 0.0  (for q[i])
    #   for j = 0 to m-1:
    #     val = A[i*m + j]
    #     s[j] += val * r_i
    #     acc += val * p[j]
    #   q[i] = acc

    # We'll accumulate q[i] in a register, and update s[j] in memory.

    # Let's use:
    # %r14 = i (outer loop counter)
    # %r15 = base of row i in A = A + i*m
    # %xmm0 = r_i
    # %xmm1 = acc for q[i]
    # %xmm2 = val
    # %xmm3 = temp
    # %xmm4 = p[j]
    # %xmm5 = s[j]

    xorq %r14, %r14  # i = 0

5:  # outer_loop (i)
    cmpq %rsi, %r14
    jge 10f

    # r_i = r[i]
    leaq (%r10,%r14,8), %r13  # r13 = r + i*8
    movsd (%r13), %xmm0  # xmm0 = r[i]

    # Row base: A + i*m*8 (since each element is 8 bytes)
    movq %r14, %rax
    imulq %rdi, %rax  # rax = i * m
    leaq (%rax,%rdx,8), %r15  # r15 = A + (i*m)*8 = start of row i

    # acc for q[i]
    xorpd %xmm1, %xmm1

    # Inner loop: j = 0 to m-1
    xorq %r11, %r11  # j = 0

6:  # inner_loop (j)
    cmpq %rdi, %r11
    jge 9f

    # A[i*m + j]
    movsd (%r15,%r11,8), %xmm2  # xmm2 = A[i*m + j]

    # s[j] += val * r_i
    # s[j] is at s + j*8
    movsd (%rcx,%r11,8), %xmm5  # xmm5 = s[j]
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3  # xmm3 = val * r_i
    addsd %xmm5, %xmm3  # xmm3 += s[j]
    movsd %xmm3, (%rcx,%r11,8)  # s[j] = xmm3

    # acc += val * p[j]
    # p[j] is at p + j*8
    movsd (%r9,%r11,8), %xmm4  # xmm4 = p[j]
    movsd %xmm2, %xmm3
    mulsd %xmm4, %xmm3  # xmm3 = val * p[j]
    addsd %xmm3, %xmm1  # xmm1 += xmm3

    incq %r11
    jmp 6b

9:
    # q[i] = acc
    movsd %xmm1, (%r8,%r14,8)

    incq %r14
    jmp 5b
10:

    # Epilogue
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
