    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    # We will use: r8 = row stride (n * 8) maybe reused inside loops

    # Check n == 0? Not required, n >= 1 by spec.
    
    # We'll use vector registers to accumulate dot products per row.
    # Outer loop: i = 0 .. n-1
    # Inner loop: j = 0 .. i

    # Save callee-saved registers (rbx, r12, r13, r14, r15) if used.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r8 = n
    movq %rdi, %r8
    # r9 = 8 * n (row stride in bytes)
    leaq (,%r8,8), %r9

    xorl %r10d, %r10d          # i = 0 (row index)

.Louter_loop:
    cmpq %r10, %r8
    jae .Ldone                 # if i >= n, exit (actually we used >= but n >= 1, safer with jo)
    # Actually, since i starts at 0, we want to run while i < n.
    # So adjust: test before increment.

    # Compute base pointer for row i of L: L + i*n*8 = rsi + i*r9
    movq %rsi, %rax
    imulq %r9, %r10            # r10 = i*r9 (but we will restore i later)
    addq %rax, %r10            # r10 now points to L + i*r9
    # Save i in e.g. r11
    movq %rdi, %r11            # Actually better: keep i in a register
    # We need i separately from pointer offset. Let's restructure:
    # Restore r10 back = i (keep counter in r12 for index, use r13 for pointer)
    movq %r10, %r12            # save pointer offset? We must be careful.
    
    # Redo: We'll keep i in r12, and use r13 as pointer row.

    # Reset r10 to i
    xorl %r10d, %r10d
    movq %rdi, %r13            # Use r13 as loop counter i
    # Better: We already have r8 = n. We need i from 0..n-1.
    
    # Let's rewrite cleanly:
    # r12 = i (counter)
    # r13 = row pointer (L + i*n*8)

    xorl %r12d, %r12d          # i = 0

.Lrow_loop:
    cmpq %r12, %r8
    jbe .Ldone                 # if i >= n, done

    # Compute row pointer = rsi + r12 * r9
    movq %r9, %rax
    imulq %r12, %rax           # r12 * r9 (offset)
    leaq (%rsi,%rax), %r13     # r13 = L + offset

    # Initialize y[i] = 0 (use xmm0 as accumulator for row i)
    xorpd %xmm0, %xmm0

    # Inner loop over j = 0 .. i
    xorl %r14d, %r14d          # j = 0

.Lcol_loop:
    cmpq %r14, %r12
    ja .Lcol_done              # if j > i, exit (since j <= i)

    # Load L[i][j] and x[j] into xmm1, xmm2
    movsd (%r13,%r14,8), %xmm1   # L[i][j]
    movsd (%rdx,%r14,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1          # multiply
    addsd %xmm1, %xmm0          # accumulate

    incq %r14
    jmp .Lcol_loop

.Lcol_done:
    # store y[i] = sum
    movsd %xmm0, (%rcx,%r12,8)

    incq %r12                   # i++
    jmp .Lrow_loop

.Ldone:
    # restore callee-saved
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmv, .-trmv
