    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V calling convention for x86-64 Linux:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A (const double*)
    # rcx = B (double*)
    
    # We need to be careful about register usage.
    # We'll save all callee-saved registers we use.
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments in callee-saved registers
    movq %rdi, %rbx      # rbx = m
    movq %rsi, %r12      # r12 = n
    movsd %xmm0, %xmm7   # xmm7 = alpha (xmm7 is callee-saved? No, but we can use it since we saved stack frame. Actually, let's save it properly or use another approach)
    
    # Actually, in System V, xmm0-xmm7 are caller-saved. We need to save what we use.
    # Let's save xmm7 explicitly on the stack, or use another approach.
    # For simplicity, let's just use xmm0 for alpha since we don't need to preserve it for callers (it's caller-saved, and we're a leaf-like function in terms of floating point if we save what we use).
    # But wait, we're modifying xmm0? No, alpha is passed in xmm0. We can keep it in xmm0 or move it.
    # Let's move alpha to xmm15 to be safe, or just use xmm0 and not worry since it's caller-saved and we're not calling any other functions.
    # Actually, the caller doesn't expect us to preserve xmm0, so we can use it. But we might overwrite it. Let's save it in a callee-saved xmm.
    # Hmm, but we're already pushing lots of registers. Let's just save alpha in a stack slot or use a register we've saved.
    
    # Let's save alpha in the local stack frame.
    subq $8, %rsp
    movsd %xmm0, (%rsp)   # save alpha on stack
    
    # A is in rdx, B is in rcx
    # Let's save them too since we'll use more registers.
    movq %rdx, %r13      # r13 = A
    movq %rcx, %r14      # r14 = B
    
    # Now the main loops.
    # for i = 0 to m-1
    #   for j = 0 to n-1
    #     sum = B[i][j]
    #     for k = i+1 to m-1
    #       sum += A[k][i] * B[k][j]
    #     B[i][j] = alpha * sum
    
    # i loop
    xorl %eax, %eax      # i = 0
    .Lcheck_i:
    cmpq %rbx, %rax      # compare i with m
    jge .Ldone_i
    
    # j loop
    xorl %esi, %esi      # j = 0
    .Lcheck_j:
    cmpq %r12, %rsi      # compare j with n
    jge .Lnext_i
    
    # Compute &B[i][j] = r14 + (i * n + j) * 8
    movq %rax, %r8
    imulq %r12, %r8      # r8 = i * n
    addq %rsi, %r8       # r8 = i * n + j
    shlq $3, %r8         # r8 *= 8
    leaq (%r14, %r8), %r8  # r8 = &B[i][j]
    
    # Load B[i][j] into xmm1 as accumulator
    movsd (%r8), %xmm1
    
    # k loop: k from i+1 to m-1
    movq %rax, %r10
    incq %r10            # k = i + 1
    .Lcheck_k:
    cmpq %rbx, %r10      # compare k with m
    jge .Lend_k
    
    # Compute &A[k][i] = r13 + (k * m + i) * 8
    movq %r10, %r11
    imulq %rbx, %r11     # r11 = k * m
    addq %rax, %r11      # r11 = k * m + i
    shlq $3, %r11        # r11 *= 8
    leaq (%r13, %r11), %r11  # r11 = &A[k][i]
    movsd (%r11), %xmm2  # xmm2 = A[k][i]
    
    # Compute &B[k][j] = r14 + (k * n + j) * 8
    movq %r10, %r11
    imulq %r12, %r11     # r11 = k * n
    addq %rsi, %r11      # r11 = k * n + j
    shlq $3, %r11        # r11 *= 8
    leaq (%r14, %r11), %r11  # r11 = &B[k][j]
    movsd (%r11), %xmm3  # xmm3 = B[k][j]
    
    # xmm1 += xmm2 * xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # k++
    incq %r10
    jmp .Lcheck_k
    
    .Lend_k:
    # B[i][j] = alpha * sum
    # Load alpha from stack
    movsd (%rsp), %xmm4
    mulsd %xmm4, %xmm1
    
    # Store back to B[i][j]
    movsd %xmm1, (%r8)
    
    # j++
    incq %rsi
    jmp .Lcheck_j
    
    .Lnext_i:
    # i++
    incq %rax
    jmp .Lcheck_i
    
    .Ldone_i:
    # Restore stack
    addq $8, %rsp        # remove the saved alpha
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size trmm, .-trmm
