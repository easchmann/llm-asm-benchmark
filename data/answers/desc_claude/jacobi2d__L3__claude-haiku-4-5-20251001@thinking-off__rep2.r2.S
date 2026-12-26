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
    # B = f(A, B) for interior elements
    movq $1, %r8       # i = 1
.loop_b_i:
    cmpq %r13, %r8
    jge .loop_b_done
    
    movq $1, %r9       # j = 1
.loop_b_j:
    cmpq %r13, %r9
    jge .loop_b_j_done
    
    # Compute index in A: i*n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Get neighbors from A
    movsd (%r14, %rax, 8), %xmm0       # A[i,j]
    
    movsd -8(%r14, %rax, 8), %xmm1     # A[i,j-1] (left)
    addsd %xmm1, %xmm0
    
    movsd 8(%r14, %rax, 8), %xmm1      # A[i,j+1] (right)
    addsd %xmm1, %xmm0
    
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%r14, %rax, 8), %xmm1       # A[i-1,j] (up)
    addsd %xmm1, %xmm0
    
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%r14, %rax, 8), %xmm1       # A[i+1,j] (down)
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in B[i,j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%rbx, %rax, 8)
    
    incq %r9
    jmp .loop_b_j
    
.loop_b_j_done:
    incq %r8
    jmp .loop_b_i
    
.loop_b_done:
    # A = f(B, A) for interior elements
    movq $1, %r8       # i = 1
.loop_a_i:
    cmpq %r13, %r8
    jge .loop_a_done
    
    movq $1, %r9       # j = 1
.loop_a_j:
    cmpq %r13, %r9
    jge .loop_a_j_done
    
    # Compute index in B: i*n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Get neighbors from B
    movsd (%rbx, %rax, 8), %xmm0       # B[i,j]
    
    movsd -8(%rbx, %rax, 8), %xmm1     # B[i,j-1] (left)
    addsd %xmm1, %xmm0
    
    movsd 8(%rbx, %rax, 8), %xmm1      # B[i,j+1] (right)
    addsd %xmm1, %xmm0
    
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%rbx, %rax, 8), %xmm1       # B[i-1,j] (up)
    addsd %xmm1, %xmm0
    
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd (%rbx, %rax, 8), %xmm1       # B[i+1,j] (down)
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in A[i,j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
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
