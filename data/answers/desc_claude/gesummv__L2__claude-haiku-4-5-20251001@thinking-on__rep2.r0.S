.globl gesummv
.align 16
gesummv:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        // n
    movq %rsi, %r13        // A
    movq %rdx, %r14        // B
    movq %r8, %r15         // x
    // %xmm0 = alpha
    // %xmm1 = beta
    // %rcx = tmp
    // %r9 = y
    
    xorq %r10, %r10        // i = 0
    
.outer_loop:
    cmpq %r12, %r10
    jge .done
    
    xorpd %xmm2, %xmm2     // accumulator for A*x
    xorpd %xmm3, %xmm3     // accumulator for B*x
    
    xorq %r11, %r11        // j = 0
    
.inner_loop:
    cmpq %r12, %r11
    jge .inner_end
    
    // Calculate linear index i*n + j
    movq %r10, %rax
    imulq %r12, %rax
    addq %r11, %rax
    
    // Load matrix elements and x[j]
    movsd (%r13,%rax,8), %xmm4    // A[i,j]
    movsd (%r14,%rax,8), %xmm5    // B[i,j]
    movsd (%r15,%r11,8), %xmm6    // x[j]
    
    // Multiply and accumulate
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm3
    
    incq %r11
    jmp .inner_loop
    
.inner_end:
    // Store tmp[i]
    movsd %xmm2, (%rcx,%r10,8)
    
    // Compute y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4    // xmm4 = alpha * (A*x)[i]
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5    // xmm5 = beta * (B*x)[i]
    
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r9,%r10,8)
    
    incq %r10
    jmp .outer_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    leave
    ret
