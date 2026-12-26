.globl jacobi2d
.text
jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    testq %rdi, %rdi
    jle .done
    
    # Check if n <= 2
    cmpq $2, %rsi
    jle .done
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = B
    
    # Load coefficient 0.2
    movsd coeff(%rip), %xmm15
    
    # Calculate n - 1 for loop bounds
    movq %r13, %r11
    subq $1, %r11          # r11 = n - 1
    
.tstep_loop:
    # First inner loop: compute B from A
    movq $1, %r8           # i = 1
.loop1_i:
    cmpq %r11, %r8
    jge .loop1_done
    
    movq $1, %r9           # j = 1
.loop1_j:
    cmpq %r11, %r9
    jge .loop1_j_done
    
    # Calculate offset = i*n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Load A[i*n + j]
    movsd (%r14, %rax, 8), %xmm0
    
    # Load A[i*n + j-1]
    movsd -8(%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i*n + j+1]
    movsd 8(%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[(i+1)*n + j]
    movq %r8, %rbx
    addq $1, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    movsd (%r14, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[(i-1)*n + j]
    movq %r8, %rbx
    subq $1, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    movsd (%r14, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store B[i*n + j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
    addq $1, %r9
    jmp .loop1_j
    
.loop1_j_done:
    addq $1, %r8
    jmp .loop1_i
    
.loop1_done:
    # Second inner loop: compute A from B
    movq $1, %r8           # i = 1
.loop2_i:
    cmpq %r11, %r8
    jge .loop2_done
    
    movq $1, %r9           # j = 1
.loop2_j:
    cmpq %r11, %r9
    jge .loop2_j_done
    
    # Calculate offset = i*n + j
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    # Load B[i*n + j]
    movsd (%r15, %rax, 8), %xmm0
    
    # Load B[i*n + j-1]
    movsd -8(%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i*n + j+1]
    movsd 8(%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[(i+1)*n + j]
    movq %r8, %rbx
    addq $1, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    movsd (%r15, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[(i-1)*n + j]
    movq %r8, %rbx
    subq $1, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    movsd (%r15, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store A[i*n + j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    addq $1, %r9
    jmp .loop2_j
    
.loop2_j_done:
    addq $1, %r8
    jmp .loop2_i
    
.loop2_done:
    subq $1, %r12
    jnz .tstep_loop
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    
.done:
    ret

.section .data
coeff: .double 0.2
