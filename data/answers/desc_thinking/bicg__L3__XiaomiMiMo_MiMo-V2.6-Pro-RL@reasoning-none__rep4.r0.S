    .text
    .globl bicg
    .type bicg, @function
bicg:
    // Arguments in System V calling convention:
    // rdi = m (long)
    // rsi = n (long)
    // rdx = A (const double *)
    // rcx = s (double *)
    // r8  = q (double *)
    // r9  = p (const double *)
    // stack = r (const double *) at 8(%rsp) on entry

    // Load r pointer from stack
    movq    8(%rsp), %rbx   // rbx = r

    // Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    // Initialize s[0..m-1] to zero
    // rdi = m, rcx = s
    movq    %rdi, %rcx      // save m in rcx temporarily? Let's re-organize.

    // Let me re-assign registers cleanly:
    // rdi = m
    // rsi = n
    // rdx = A
    // rcx = s
    // r8  = q
    // r9  = p
    // rbx = r

    // Need m in r12, n in r13 to free rdi/rsi
    movq    %rdi, %r12      // r12 = m
    movq    %rsi, %r13      // r13 = n

    // Save A base pointer in rbp
    movq    %rdx, %rbp      // rbp = A (current row pointer)

    // Zero out s (m doubles)
    // vectorized: 4 doubles at a time using AVX
    xorl    %eax, %eax      // eax = 0 (counter/offset)
    vpxor   %ymm0, %ymm0, %ymm0

zero_s_loop:
    // Check how many doubles remain
    movq    %r12, %rdi
    subq    %rax, %rdi      // remaining = m - i
    jz      zero_s_done

    cmpq    $4, %rdi
    jb      zero_s_tail

    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     zero_s_loop

zero_s_tail:
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     zero_s_loop

zero_s_done:

    // Main loop over rows i = 0 .. n-1
    // For each row i:
    //   qi = 0
    //   ri = r[i]
    //   For each col j = 0 .. m-1:
    //     aij = A[i*m + j]
    //     s[j] += aij * ri
    //     qi += aij * p[j]
    //   q[i] = qi

    xorl    %r14d, %r14d    // r14 = i (row index)

outer_loop:
    cmpq    %r13, %r14      // compare i with n
    jge     outer_done

    // Load ri = r[i]
    vmovsd  (%rbx,%r14,8), %xmm15  // xmm15 = ri

    // Initialize qi = 0
    vxorpd  %xmm14, %xmm14, %xmm14  // xmm14 = qi = 0

    // Inner loop over j
    xorl    %edi, %edi      // edi = j (col index)

inner_loop:
    cmpq    %r12, %rdi      // compare j with m
    jge     inner_done

    // Load aij = A[i*m + j] = *rbp (since rbp points to current row, j offset)
    vmovsd  (%rbp,%rdi,8), %xmm0  // xmm0 = aij

    // Load p[j]
    vmovsd  (%r9,%rdi,8), %xmm1   // xmm1 = p[j]

    // s[j] += aij * ri
    vmulsd  %xmm0, %xmm15, %xmm2  // xmm2 = aij * ri
    vaddsd  (%rcx,%rdi,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%rcx,%rdi,8)

    // qi += aij * p[j]
    vmulsd  %xmm0, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm14, %xmm14

    // j++
    addq    $1, %rdi
    jmp     inner_loop

inner_done:
    // q[i] = qi
    vmovsd  %xmm14, (%r8,%r14,8)

    // Advance rbp to next row: rbp += m * 8 bytes
    leaq    (%rbp,%r12,8), %rbp

    // i++
    addq    $1, %r14
    jmp     outer_loop

outer_done:

    // Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret
    .size bicg, .-bicg
