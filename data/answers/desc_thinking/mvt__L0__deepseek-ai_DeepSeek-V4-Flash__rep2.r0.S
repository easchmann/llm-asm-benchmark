.globl mvt
.text
mvt:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    # Move n to r10 as a counter
    movq %rdi, %r10
    
    # Check if n is 0 (shouldn't be, but just in case)
    testq %r10, %r10
    jz .Ldone
    
    # Allocate stack space for temporary storage
    # We'll need for the second loop to access A^T
    # Use stack space: 16 bytes for 2 doubles per iteration max
    # Actually we'll just recompute indices, no stack needed
    
    # Save pointers to y arrays and matrix
    movq %rcx, %r11       # r11 = y_1
    movq %r8, %r12        # r12 = y_2
    movq %r9, %r13        # r13 = A
    
    # ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    xorl %ebx, %ebx       # i = 0
.Lloop1_outer:
    cmpq %r10, %rbx
    jge .Lloop1_done
    
    # Compute offset: i*n
    imulq %r10, %rbx, %r14
    # r14 = i*n
    
    # Initialize sum to zero
    xorpd %xmm0, %xmm0
    
    xorl %ebp, %ebp       # j = 0
.Lloop1_inner:
    cmpq %r10, %rbp
    jge .Lloop1_inner_done
    
    # Load A[i*n + j]
    movq %r14, %rax
    addq %rbp, %rax
    movsd (%r13,%rax,8), %xmm1   # A[i*n+j]
    
    # Load y_1[j]
    movsd (%r11,%rbp,8), %xmm2   # y_1[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbp
    jmp .Lloop1_inner
.Lloop1_inner_done:
    
    # Update x1[i]
    movsd (%rsi,%rbx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rbx,8)
    
    incq %rbx
    jmp .Lloop1_outer
.Lloop1_done:
    
    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    xorl %ebx, %ebx       # i = 0
.Lloop2_outer:
    cmpq %r10, %rbx
    jge .Lloop2_done
    
    # Initialize sum to zero
    xorpd %xmm0, %xmm0
    
    xorl %ebp, %ebp       # j = 0
.Lloop2_inner:
    cmpq %r10, %rbp
    jge .Lloop2_inner_done
    
    # Compute index: j*n + i
    imulq %r10, %rbp, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm1   # A[j*n+i]
    
    # Load y_2[j]
    movsd (%r12,%rbp,8), %xmm2   # y_2[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rbp
    jmp .Lloop2_inner
.Lloop2_inner_done:
    
    # Update x2[i]
    movsd (%rdx,%rbx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rbx,8)
    
    incq %rbx
    jmp .Lloop2_outer
.Lloop2_done:
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
