.globl jacobi1d
.text

jacobi1d:
    # Arguments (System V calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Early exit if tsteps <= 0 or n <= 2
    testq %rdi, %rdi
    jle .done
    testq %rsi, %rsi
    jle .done
    cmpq $2, %rsi
    jle .done
    
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbp        # rbp = tsteps
    movq %rsi, %rbx        # rbx = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B
    
    xorq %r14, %r14        # r14 = step counter
    
.step_loop:
    cmpq %r14, %rbp
    jge .cleanup
    
    # Update B based on A
    # for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    movq $1, %r15         # r15 = i
    
.update_B_loop:
    cmpq %r15, %rbx
    jge .update_B_done
    leaq -1(%r15), %rax
    cmpq %rax, %rbx
    jge .update_B_done
    
    # Load A[i-1], A[i], A[i+1]
    movq %r15, %rax
    subq $1, %rax
    movsd (%r12, %rax, 8), %xmm0  # A[i-1]
    
    movsd (%r12, %r15, 8), %xmm1  # A[i]
    
    movq %r15, %rax
    addq $1, %rax
    movsd (%r12, %rax, 8), %xmm2  # A[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .div3(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r13, %r15, 8)
    
    incq %r15
    jmp .update_B_loop
    
.update_B_done:
    # Update A based on B
    # for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq $1, %r15         # r15 = i
    
.update_A_loop:
    cmpq %r15, %rbx
    jge .update_A_done
    leaq -1(%r15), %rax
    cmpq %rax, %rbx
    jge .update_A_done
    
    # Load B[i-1], B[i], B[i+1]
    movq %r15, %rax
    subq $1, %rax
    movsd (%r13, %rax, 8), %xmm0  # B[i-1]
    
    movsd (%r13, %r15, 8), %xmm1  # B[i]
    
    movq %r15, %rax
    addq $1, %rax
    movsd (%r13, %rax, 8), %xmm2  # B[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    movsd .div3(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%r12, %r15, 8)
    
    incq %r15
    jmp .update_A_loop
    
.update_A_done:
    incq %r14
    jmp .step_loop
    
.cleanup:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.done:
    ret

.section .rodata
.div3:
    .double 3.0
