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
    
    # Preserve n in rbp
    movq %rdi, %rbp
    
    # Check if n is 0 (shouldn't be, but just in case)
    testq %rbp, %rbp
    jz .Ldone
    
    # Save pointers
    movq %rsi, %r12       # r12 = x1
    movq %rdx, %r13       # r13 = x2
    movq %rcx, %r14       # r14 = y_1
    movq %r8, %r15        # r15 = y_2
    movq %r9, %rbx        # rbx = A
    
    # ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    xorq %r10, %r10       # i = 0
.Lloop1_outer:
    cmpq %rbp, %r10
    jge .Lloop1_done
    
    # Compute row offset: i*n
    movq %r10, %rcx
    imulq %rbp, %rcx      # rcx = i*n
    
    # Initialize sum to zero
    xorpd %xmm0, %xmm0
    
    xorq %r11, %r11       # j = 0
.Lloop1_inner:
    cmpq %rbp, %r11
    jge .Lloop1_inner_done
    
    # Compute index: i*n + j
    movq %rcx, %rax
    addq %r11, %rax
    movsd (%rbx,%rax,8), %xmm1   # A[i*n+j]
    
    movsd (%r14,%r11,8), %xmm2   # y_1[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .Lloop1_inner
.Lloop1_inner_done:
    
    # Update x1[i]
    movsd (%r12,%r10,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r12,%r10,8)
    
    incq %r10
    jmp .Lloop1_outer
.Lloop1_done:
    
    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    xorq %r10, %r10       # i = 0
.Lloop2_outer:
    cmpq %rbp, %r10
    jge .Lloop2_done
    
    # Initialize sum to zero
    xorpd %xmm0, %xmm0
    
    xorq %r11, %r11       # j = 0
.Lloop2_inner:
    cmpq %rbp, %r11
    jge .Lloop2_inner_done
    
    # Compute index: j*n + i
    movq %r11, %rax
    imulq %rbp, %rax
    addq %r10, %rax
    movsd (%rbx,%rax,8), %xmm1   # A[j*n+i]
    
    movsd (%r15,%r11,8), %xmm2   # y_2[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r11
    jmp .Lloop2_inner
.Lloop2_inner_done:
    
    # Update x2[i]
    movsd (%r13,%r10,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    
    incq %r10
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
