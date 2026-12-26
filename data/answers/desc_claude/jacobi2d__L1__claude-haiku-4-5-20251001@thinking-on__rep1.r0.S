.globl jacobi2d
jacobi2d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments to callee-saved registers
    movq %rdi, %r12         # r12 = tsteps
    movq %rsi, %r13         # r13 = n
    movq %rdx, %r14         # r14 = A
    movq %rcx, %r15         # r15 = B
    
    # Load 0.2 constant
    movsd const_0_2(%rip), %xmm15
    
    # rax = n - 1 (loop limit for i and j)
    movq %r13, %rax
    decq %rax
    
    # Main timestep loop
tstep_loop:
    # Phase 1: Compute B from A
    movq $1, %r8            # i = 1
    
phase1_i_loop:
    cmpq %rax, %r8          # if i >= n-1, exit
    jge phase1_done
    
    movq %r8, %r9
    imulq %r13, %r9         # r9 = i * n
    
    movq $1, %r10           # j = 1
    
phase1_j_loop:
    cmpq %rax, %r10         # if j >= n-1, exit
    jge phase1_i_next
    
    movq %r9, %r11
    addq %r10, %r11         # r11 = i*n + j
    
    # Load 5 values from A and sum them
    movsd (%r14, %r11, 8), %xmm0       # A[i*n+j]
    movsd -8(%r14, %r11, 8), %xmm1    # A[i*n+j-1]
    movsd 8(%r14, %r11, 8), %xmm2     # A[i*n+j+1]
    
    movq %r11, %rbx
    addq %r13, %rbx                     # rbx = (i+1)*n + j
    movsd (%r14, %rbx, 8), %xmm3       # A[(i+1)*n+j]
    
    movq %r11, %rbx
    subq %r13, %rbx                     # rbx = (i-1)*n + j
    movsd (%r14, %rbx, 8), %xmm4       # A[(i-1)*n+j]
    
    # Sum all 5 values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store result in B[i*n+j]
    movsd %xmm0, (%r15, %r11, 8)
    
    incq %r10
    jmp phase1_j_loop
    
phase1_i_next:
    incq %r8
    jmp phase1_i_loop
    
phase1_done:
    
    # Phase 2: Compute A from B
    movq $1, %r8            # i = 1
    
phase2_i_loop:
    cmpq %rax, %r8          # if i >= n-1, exit
    jge phase2_done
    
    movq %r8, %r9
    imulq %r13, %r9         # r9 = i * n
    
    movq $1, %r10           # j = 1
    
phase2_j_loop:
    cmpq %rax, %r10         # if j >= n-1, exit
    jge phase2_i_next
    
    movq %r9, %r11
    addq %r10, %r11         # r11 = i*n + j
    
    # Load 5 values from B and sum them
    movsd (%r15, %r11, 8), %xmm0       # B[i*n+j]
    movsd -8(%r15, %r11, 8), %xmm1    # B[i*n+j-1]
    movsd 8(%r15, %r11, 8), %xmm2     # B[i*n+j+1]
    
    movq %r11, %rbx
    addq %r13, %rbx                     # rbx = (i+1)*n + j
    movsd (%r15, %rbx, 8), %xmm3       # B[(i+1)*n+j]
    
    movq %r11, %rbx
    subq %r13, %rbx                     # rbx = (i-1)*n + j
    movsd (%r15, %rbx, 8), %xmm4       # B[(i-1)*n+j]
    
    # Sum all 5 values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store result in A[i*n+j]
    movsd %xmm0, (%r14, %r11, 8)
    
    incq %r10
    jmp phase2_j_loop
    
phase2_i_next:
    incq %r8
    jmp phase2_i_loop
    
phase2_done:
    
    # Decrement tsteps and loop
    decq %r12
    jnz tstep_loop
    
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.section .data
const_0_2: .double 0.2
