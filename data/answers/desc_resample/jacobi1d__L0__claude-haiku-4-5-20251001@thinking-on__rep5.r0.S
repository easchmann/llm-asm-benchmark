.globl jacobi1d
.text
jacobi1d:
    # Arguments:
    # %rdi = tsteps (at least 1)
    # %rsi = n (at least 3)
    # %rdx = A pointer
    # %rcx = B pointer
    
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments in callee-saved registers
    movq %rdi, %r12        # %r12 = tsteps
    movq %rsi, %r13        # %r13 = n
    movq %rdx, %r14        # %r14 = A
    movq %rcx, %r15        # %r15 = B
    
    # %r8 = t (outer loop counter)
    xorq %r8, %r8
    
    # Prepare 3.0 constant in %xmm6
    movl $3, %eax
    cvtsi2sd %eax, %xmm6
    
.outer_loop:
    cmpq %r12, %r8
    jge .done
    
    # First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq $1, %r9           # %r9 = i = 1
    movq %r13, %r10        # %r10 = n
    decq %r10              # %r10 = n - 1
    
.loop_B:
    cmpq %r10, %r9
    jge .loop_B_done
    
    # Load A[i-1], A[i], A[i+1] and sum
    movsd -8(%r14, %r9, 8), %xmm0
    addsd (%r14, %r9, 8), %xmm0
    addsd 8(%r14, %r9, 8), %xmm0
    divsd %xmm6, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%r15, %r9, 8)
    
    incq %r9
    jmp .loop_B
    
.loop_B_done:
    
    # Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %r9           # %r9 = i = 1
    movq %r13, %r10        # %r10 = n
    decq %r10              # %r10 = n - 1
    
.loop_A:
    cmpq %r10, %r9
    jge .loop_A_done
    
    # Load B[i-1], B[i], B[i+1] and sum
    movsd -8(%r15, %r9, 8), %xmm0
    addsd (%r15, %r9, 8), %xmm0
    addsd 8(%r15, %r9, 8), %xmm0
    divsd %xmm6, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%r14, %r9, 8)
    
    incq %r9
    jmp .loop_A
    
.loop_A_done:
    incq %r8
    jmp .outer_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
