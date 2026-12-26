    .text
    .globl scal
    .type scal, @function
scal:
    # System V: rdi = n (long), rsi = a (double), rdx = x (double*)
    # a is in xmm0 (low 64 bits) per floating point arg passing
    
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    
    # Move n to rbx (callee-saved)
    movq %rdi, %rbx
    
    # Load scalar a into both halves of xmm1 for vector operations
    # xmm0 contains a in low 64 bits
    movddup %xmm0, %xmm1    # Broadcast a to both halves
    
    # Initialize index i = 0 in r12 (callee-saved)
    xorl %r12d, %r12d
    
    # Check if n >= 2 for vector path
    cmpq $2, %rbx
    jb .L_scalar_loop
    
    # Vectorized main loop processing 2 doubles per iteration
.L_vector_loop:
    # Process 2 elements
    movupd (%rdx, %r12, 8), %xmm2   # Load 2 doubles from x[i]
    mulpd %xmm1, %xmm2              # Multiply by [a, a]
    movupd %xmm2, (%rdx, %r12, 8)   # Store back
    
    # Advance index by 2
    addq $2, %r12
    
    # Check if we still have at least 2 elements: i+2 <= n
    leaq 2(%r12), %rax
    cmpq %rbx, %rax
    jbe .L_vector_loop
    
    # Handle possible leftover element if n is odd
    cmpq %rbx, %r12
    jae .L_done
    
    # One leftover element (n odd)
    movsd (%rdx, %r12, 8), %xmm0
    mulsd %xmm1, %xmm0      # multiply by scalar from xmm1[0]
    movsd %xmm0, (%rdx, %r12, 8)
    jmp .L_done
    
.L_scalar_loop:
    # Scalar loop for n < 2 (only n=1 possible since n >= 1)
    movsd (%rdx), %xmm0
    mulsd %xmm1, %xmm0      # multiply by scalar
    movsd %xmm0, (%rdx)
    
.L_done:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret
.size scal, .-scal
