.section .text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Save callee-saved registers we modify
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move arguments to callee-saved registers
    movq %rdi, %r13       # n
    movq %rsi, %r14       # data
    movq %rdx, %r15       # nbins
    movq %rcx, %r12       # hist
    
    # Zero initialize hist array
    testq %r15, %r15
    jz .Lzero_done
    
    # Use vectorized stores for zeroing (4 elements = 32 bytes per iteration)
    pxor %xmm0, %xmm0
    movq %r15, %rbx
    shrq $2, %rbx         # nbins / 4
    testq %rbx, %rbx
    jz .Lzero_scalar
    
    movq %r12, %rbp       # hist pointer
.Lzero_vec:
    movdqu %xmm0, (%rbp)
    addq $32, %rbp
    decq %rbx
    jnz .Lzero_vec
    
.Lzero_scalar:
    movq %r15, %rbx
    andq $3, %rbx         # remaining elements (nbins % 4)
    testq %rbx, %rbx
    jz .Lzero_done
    
    leaq (%r12,%r15,8), %rbp  # end of hist array
    subq %rbx, %rbp           # point to first remaining element
.Lzero_scalar_loop:
    movq $0, (%rbp)
    addq $8, %rbp
    decq %rbx
    jnz .Lzero_scalar_loop
    
.Lzero_done:
    # Main histogram loop
    testq %r13, %r13
    jz .Ldone
    
    movq %r14, %rbp       # data pointer
    movq %r12, %rbx       # hist pointer
    
    # Process 4 elements at a time
    movq %r13, %rax
    shrq $2, %rax         # n / 4
    testq %rax, %rax
    jz .Lmain_scalar
    
.Lmain_vec:
    # Load 4 data indices
    movq (%rbp), %r8
    movq 8(%rbp), %r9
    movq 16(%rbp), %r10
    movq 24(%rbp), %r11
    
    # Increment histogram bins
    addq $1, (%rbx,%r8,8)
    addq $1, (%rbx,%r9,8)
    addq $1, (%rbx,%r10,8)
    addq $1, (%rbx,%r11,8)
    
    addq $32, %rbp
    decq %rax
    jnz .Lmain_vec
    
.Lmain_scalar:
    # Process remaining elements (n % 4)
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .Ldone
    
.Lmain_scalar_loop:
    movq (%rbp), %r8
    addq $1, (%rbx,%r8,8)
    addq $8, %rbp
    decq %rax
    jnz .Lmain_scalar_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    retq
.size histogram, .-histogram
