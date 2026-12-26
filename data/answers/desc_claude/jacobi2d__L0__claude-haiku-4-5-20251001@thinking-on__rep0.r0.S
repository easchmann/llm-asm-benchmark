.globl jacobi2d
jacobi2d:
    // rdi = tsteps
    // rsi = n
    // rdx = A
    // rcx = B
    
    // Check for zero-length inputs
    testq %rdi, %rdi
    jz .exit
    
    testq %rsi, %rsi
    jz .exit
    
    // Save non-volatile registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12         // r12 = tsteps
    movq %rsi, %r13         // r13 = n
    movq %rdx, %r14         // r14 = A
    movq %rcx, %r15         // r15 = B
    
    // Precompute 0.2 as a double-precision float
    movq $0x3fc999999999999a, %rax
    movq %rax, %xmm15
    
    // Compute n-1 for loop bounds
    leaq -1(%r13), %r8      // r8 = n-1
    
    // Time step loop counter
    xorq %r9, %r9           // r9 = t
    
.time_loop:
    cmpq %r12, %r9
    jge .time_loop_end
    
    // === UPDATE B FROM A ===
    movq $1, %r10           // r10 = i
.loop_b_i:
    cmpq %r8, %r10
    jge .update_a
    
    movq $1, %r11           // r11 = j
.loop_b_j:
    cmpq %r8, %r11
    jge .loop_b_i_next
    
    // Calculate base index: i*n + j
    movq %r10, %rax
    imulq %r13, %rax        // rax = i*n
    addq %r11, %rax         // rax = i*n + j
    
    // Load the 5-point stencil from A
    movsd (%r14, %rax, 8), %xmm0        // A[i*n + j]
    movsd -8(%r14, %rax, 8), %xmm1     // A[i*n + j-1]
    movsd 8(%r14, %rax, 8), %xmm2      // A[i*n + j+1]
    
    movq %rax, %rbx
    subq %r13, %rbx         // rbx = (i-1)*n + j
    movsd (%r14, %rbx, 8), %xmm3       // A[(i-1)*n + j]
    
    movq %rax, %rbx
    addq %r13, %rbx         // rbx = (i+1)*n + j
    movsd (%r14, %rbx, 8), %xmm4       // A[(i+1)*n + j]
    
    // Sum the five values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    // Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    // Store result to B[i*n + j]
    movsd %xmm0, (%r15, %rax, 8)
    
    incq %r11
    jmp .loop_b_j
    
.loop_b_i_next:
    incq %r10
    jmp .loop_b_i
    
.update_a:
    // === UPDATE A FROM B ===
    movq $1, %r10           // r10 = i
.loop_a_i:
    cmpq %r8, %r10
    jge .time_loop_next
    
    movq $1, %r11           // r11 = j
.loop_a_j:
    cmpq %r8, %r11
    jge .loop_a_i_next
    
    // Calculate base index: i*n + j
    movq %r10, %rax
    imulq %r13, %rax        // rax = i*n
    addq %r11, %rax         // rax = i*n + j
    
    // Load the 5-point stencil from B
    movsd (%r15, %rax, 8), %xmm0       // B[i*n + j]
    movsd -8(%r15, %rax, 8), %xmm1    // B[i*n + j-1]
    movsd 8(%r15, %rax, 8), %xmm2     // B[i*n + j+1]
    
    movq %rax, %rbx
    subq %r13, %rbx         // rbx = (i-1)*n + j
    movsd (%r15, %rbx, 8), %xmm3      // B[(i-1)*n + j]
    
    movq %rax, %rbx
    addq %r13, %rbx         // rbx = (i+1)*n + j
    movsd (%r15, %rbx, 8), %xmm4      // B[(i+1)*n + j]
    
    // Sum the five values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    // Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    // Store result to A[i*n + j]
    movsd %xmm0, (%r14, %rax, 8)
    
    incq %r11
    jmp .loop_a_j
    
.loop_a_i_next:
    incq %r10
    jmp .loop_a_i
    
.time_loop_next:
    incq %r9
    jmp .time_loop
    
.time_loop_end:
    // Restore non-volatile registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
    
.exit:
    ret
