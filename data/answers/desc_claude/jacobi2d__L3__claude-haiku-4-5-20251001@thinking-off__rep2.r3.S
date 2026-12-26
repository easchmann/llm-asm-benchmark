.globl jacobi2d

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    # Check if tsteps <= 0
    testq %rdi, %rdi
    jle .done
    
    # Check if n < 3
    cmpq $3, %rsi
    jl .done
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    subq $8, %rsp      # Align stack to 16 bytes
    
    movq %rdi, %r12    # r12 = tsteps
    movq %rsi, %r13    # r13 = n
    movq %rdx, %r14    # r14 = A
    movq %rcx, %rbx    # rbx = B
    
    # Coefficient 0.2
    movsd coeff_0_2(%rip), %xmm15
    
.timestep_loop:
    # B = f(A, B) for interior elements (1 <= i, j <= n-2)
    movq $1, %r8       # i = 1
.loop_b_i:
    movq %r13, %rax
    subq $1, %rax      # n-1
    cmpq %rax, %r8
    jge .loop_b_done
    
    movq $1, %r9       # j = 1
.loop_b_j:
    cmpq %rax, %r9
    jge .loop_b_j_done
    
    # Compute index in A: i*n + j
    movq %r8, %r10
    imulq %r13, %r10
    addq %r9, %r10
    
    # Get center element A[i,j]
    movsd (%r14, %r10, 8), %xmm0
    
    # Add left neighbor A[i,j-1]
    movsd -8(%r14, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add right neighbor A[i,j+1]
    movsd 8(%r14, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add up neighbor A[i-1,j]
    movq %r8, %r11
    subq $1, %r11
    imulq %r13, %r11
    addq %r9, %r11
    movsd (%r14, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add down neighbor A[i+1,j]
    movq %r8, %r11
    addq $1, %r11
    imulq %r13, %r11
    addq %r9, %r11
    movsd (%r14, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in B[i,j]
    movsd %xmm0, (%rbx, %r10, 8)
    
    incq %r9
    jmp .loop_b_j
    
.loop_b_j_done:
    incq %r8
    jmp .loop_b_i
    
.loop_b_done:
    # A = f(B, A) for interior elements (1 <= i, j <= n-2)
    movq $1, %r8       # i = 1
.loop_a_i:
    movq %r13, %rax
    subq $1, %rax      # n-1
    cmpq %rax, %r8
    jge .loop_a_done
    
    movq $1, %r9       # j = 1
.loop_a_j:
    cmpq %rax, %r9
    jge .loop_a_j_done
    
    # Compute index in B: i*n + j
    movq %r8, %r10
    imulq %r13, %r10
    addq %r9, %r10
    
    # Get center element B[i,j]
    movsd (%rbx, %r10, 8), %xmm0
    
    # Add left neighbor B[i,j-1]
    movsd -8(%rbx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add right neighbor B[i,j+1]
    movsd 8(%rbx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add up neighbor B[i-1,j]
    movq %r8, %r11
    subq $1, %r11
    imulq %r13, %r11
    addq %r9, %r11
    movsd (%rbx, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add down neighbor B[i+1,j]
    movq %r8, %r11
    addq $1, %r11
    imulq %r13, %r11
    addq %r9, %r11
    movsd (%rbx, %r11, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in A[i,j]
    movsd %xmm0, (%r14, %r10, 8)
    
    incq %r9
    jmp .loop_a_j
    
.loop_a_j_done:
    incq %r8
    jmp .loop_a_i
    
.loop_a_done:
    decq %r12
    jnz .timestep_loop
    
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
.done:
    ret

.section .rodata
coeff_0_2:
    .double 0.2
