.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n  
    # rdx = A
    # rcx = B
    
    # Preserve callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Register assignment
    movq %rdi, %r12    # r12 = tsteps
    movq %rsi, %r13    # r13 = n
    movq %rdx, %r14    # r14 = A
    movq %rcx, %r15    # r15 = B
    
    # Load constant 0.2
    movsd .jacobi_coeff(%rip), %xmm0
    
    # Precompute n-2 for loop bounds
    movq %r13, %r11
    subq $2, %r11      # r11 = n - 2
    
    # Check if tsteps > 0
    cmpq $0, %r12
    jle .done
    
    # Outer loop: for each timestep
    xorq %r8, %r8      # r8 = timestep counter
.timestep_loop:
    cmpq %r12, %r8
    jge .done
    
    # === Update B from A ===
    movq $1, %r9       # r9 = i
.loop_b_i:
    cmpq %r11, %r9
    jg .loop_b_i_end
    
    movq $1, %r10      # r10 = j
.loop_b_j:
    cmpq %r11, %r10
    jg .loop_b_j_end
    
    # Calculate offset: i*n + j
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    
    # Load A[i,j]
    movsd (%r14,%rax,8), %xmm1
    
    # Add A[i-1, j]
    movq %rax, %rcx
    subq %r13, %rcx
    addsd (%r14,%rcx,8), %xmm1
    
    # Add A[i+1, j]
    movq %rax, %rcx
    addq %r13, %rcx
    addsd (%r14,%rcx,8), %xmm1
    
    # Add A[i, j-1]
    movq %rax, %rcx
    subq $1, %rcx
    addsd (%r14,%rcx,8), %xmm1
    
    # Add A[i, j+1]
    movq %rax, %rcx
    addq $1, %rcx
    addsd (%r14,%rcx,8), %xmm1
    
    # Multiply by 0.2 and store in B[i, j]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r15,%rax,8)
    
    incq %r10
    jmp .loop_b_j
    
.loop_b_j_end:
    incq %r9
    jmp .loop_b_i
    
.loop_b_i_end:
    
    # === Update A from B ===
    movq $1, %r9       # r9 = i
.loop_a_i:
    cmpq %r11, %r9
    jg .loop_a_i_end
    
    movq $1, %r10      # r10 = j
.loop_a_j:
    cmpq %r11, %r10
    jg .loop_a_j_end
    
    # Calculate offset: i*n + j
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    
    # Load B[i,j]
    movsd (%r15,%rax,8), %xmm1
    
    # Add B[i-1, j]
    movq %rax, %rcx
    subq %r13, %rcx
    addsd (%r15,%rcx,8), %xmm1
    
    # Add B[i+1, j]
    movq %rax, %rcx
    addq %r13, %rcx
    addsd (%r15,%rcx,8), %xmm1
    
    # Add B[i, j-1]
    movq %rax, %rcx
    subq $1, %rcx
    addsd (%r15,%rcx,8), %xmm1
    
    # Add B[i, j+1]
    movq %rax, %rcx
    addq $1, %rcx
    addsd (%r15,%rcx,8), %xmm1
    
    # Multiply by 0.2 and store in A[i, j]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rax,8)
    
    incq %r10
    jmp .loop_a_j
    
.loop_a_j_end:
    incq %r9
    jmp .loop_a_i
    
.loop_a_i_end:
    
    incq %r8
    jmp .timestep_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.jacobi_coeff:
    .double 0.2
